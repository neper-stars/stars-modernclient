module Warnings exposing (all)

{-| What will not work this year, for the player to see before they submit their orders. The original only shows it next to
each order: these are its texts.
-}

import Format
import Orders
import Turn exposing (CargoKind(..), Fleet, Planet, Product(..), Task(..), TransportAction(..), Turn)
import WaypointTask


{-| By fleet and planet, with the orders already done in the turn.
-}
all : Turn -> List ( String, List String )
all turn =
    List.filterMap (ofFleet turn) turn.fleets
        ++ List.filterMap (ofPlanet turn) turn.planets
        |> List.filter (Tuple.second >> List.isEmpty >> not)


ofFleet : Turn -> Fleet -> Maybe ( String, List String )
ofFleet turn fleet =
    fleet.orders
        |> Maybe.map
            (\{ here } ->
                let
                    stops =
                        { name = "", position = fleet.position, target = Nothing, task = here }
                            :: List.map (\waypoint -> { name = Format.waypoint waypoint ++ ": ", position = waypoint.position, target = Just waypoint.to, task = waypoint.task }) fleet.route

                    ofStop index stop =
                        WaypointTask.notes turn (loaded (List.take index stops) fleet) { position = stop.position, target = stop.target, task = stop.task }
                            |> List.filter .problem
                            |> List.map (\{ text } -> stop.name ++ text)
                in
                ( fleet.name, nextFlight fleet ++ List.concat (List.indexedMap ofStop stops) )
            )


{-| Only the next one: until the others, the fleet can find fuel, and the player can change its orders.
-}
nextFlight : Fleet -> List String
nextFlight fleet =
    case ( fleet.route, fleet.cargo ) of
        ( next :: _, Just { fuel } ) ->
            if next.stargate then
                if next.years == Nothing then
                    [ Format.waypoint next ++ ": Use Stargate - " ++ Orders.timeTo 1 fleet ]

                else
                    []

            else if next.fuel > fuel then
                [ Format.waypoint next ++ ": Est Fuel Usage " ++ Format.number next.fuel ++ "mg, Fuel " ++ Format.number fuel ++ "mg" ]

            else
                []

        _ ->
            []


{-| With some colonists, when it loads them on its way.
-}
loaded : List { stop | task : Maybe Task } -> Fleet -> Fleet
loaded before fleet =
    let
        loads { cargo, action } =
            cargo == Colonists && not (List.member action [ UnloadAll, UnloadExactly ])

        isLoading { task } =
            case task of
                Just (Transport orders) ->
                    List.any loads orders

                _ ->
                    False
    in
    if List.any isLoading before then
        { fleet | cargo = Maybe.map (\cargo -> { cargo | colonists = max 100 cargo.colonists }) fleet.cargo }

    else
        fleet


{-| Packets for a planet of the player that cannot catch them. Two drivers catch what is 1 warp faster.
-}
ofPlanet : Turn -> Planet -> Maybe ( String, List String )
ofPlanet turn planet =
    let
        catches receiver =
            case receiver.economy |> Maybe.andThen .starbase of
                Just { driver, drivers } ->
                    if drivers then
                        driver + 1

                    else
                        driver

                Nothing ->
                    0

        warning warp receiver =
            if receiver.owner /= Just turn.player || catches receiver >= warp then
                []

            else if catches receiver == 0 then
                [ receiver.name ++ ": Warning: The receiving planet must have a mass driver or it will take damage." ]

            else
                [ receiver.name ++ ": Warning: The receiving planet must have a mass driver at least as capable or it will take damage." ]
    in
    planet.economy
        |> Maybe.andThen
            (\{ packets, queue } ->
                if List.any (.product >> isPacket) queue then
                    packets |> Maybe.andThen (\target -> Turn.planetWith target.planet turn |> Maybe.map (warning target.warp >> Tuple.pair planet.name))

                else
                    Nothing
            )


isPacket : Product -> Bool
isPacket product =
    case product of
        Structure name ->
            String.endsWith "Packet" name

        _ ->
            False
