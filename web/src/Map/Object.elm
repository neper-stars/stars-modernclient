module Map.Object exposing (Object(..), all, at, command, first, isFleet, isMinerals, isOf, isPlanet, motion, name, near, next, position, refresh, same)

{-| What can be selected on the map.
-}

import Map.Viewport as Viewport exposing (Viewport)
import Turn exposing (Course, Point, Turn)


type Object
    = Planet Turn.Planet
    | Fleet Turn.Fleet
    | Wormhole Turn.Wormhole
    | Trader Turn.Trader
    | Packet Turn.Packet
    | Salvage Turn.Salvage
    | Minefield Turn.Minefield


{-| In the order in which a click selects those of the same place.
-}
all : Turn -> List Object
all turn =
    List.concat
        [ List.map Planet turn.planets
        , List.map Fleet turn.fleets
        , List.map Wormhole turn.wormholes
        , List.map Trader turn.traders
        , List.map Packet turn.packets
        , List.map Salvage turn.salvages
        , List.map Minefield turn.minefields
        ]


position : Object -> Point
position object =
    case object of
        Planet planet ->
            planet.position

        Fleet fleet ->
            fleet.position

        Wormhole wormhole ->
            wormhole.position

        Trader trader ->
            trader.position

        Packet packet ->
            packet.position

        Salvage salvage ->
            salvage.position

        Minefield minefield ->
            minefield.position


name : Turn -> Object -> String
name turn object =
    case object of
        Planet planet ->
            planet.name

        Fleet fleet ->
            if fleet.owner == turn.player then
                fleet.name

            else
                Turn.playerName turn fleet.owner ++ " " ++ fleet.name

        Wormhole _ ->
            "Wormhole"

        Trader _ ->
            "Mystery Trader"

        Packet packet ->
            if packet.owner == turn.player then
                "Mineral Packet"

            else
                Turn.playerName turn packet.owner ++ " Mineral Packet"

        Salvage _ ->
            "Salvage"

        Minefield minefield ->
            Turn.playerName turn minefield.owner ++ " Mine Field"


{-| Where something goes, and how fast. Nothing for the fleets of the player: they have a route.
-}
motion : Turn -> Object -> Maybe { warp : Int, course : Course }
motion turn object =
    let
        moving warp =
            Maybe.map (\course -> { warp = warp, course = course })
    in
    case object of
        Fleet { seen } ->
            seen |> Maybe.andThen (\{ warp, course } -> moving warp course)

        Trader { warp, course } ->
            moving warp course

        Packet packet ->
            Turn.planetWith packet.destination turn
                |> Maybe.andThen (\planet -> Turn.courseTo planet.position packet.position)
                |> moving packet.warp

        _ ->
            Nothing


{-| The same object, as it is in this turn: orders change planets and fleets. When a fleet is not there any more, it is something
of the player at the same place, that perhaps has its ships.
-}
refresh : Turn -> Object -> Maybe Object
refresh turn object =
    case object of
        Planet planet ->
            Turn.planetWith planet.id turn |> Maybe.map Planet

        Fleet fleet ->
            case Turn.fleetWith { owner = fleet.owner, number = fleet.number } turn of
                Just present ->
                    Just (Fleet present)

                Nothing ->
                    let
                        others =
                            at fleet.position turn |> List.filter (isOf turn.player)
                    in
                    List.filter isFleet others ++ others |> List.head

        _ ->
            all turn |> List.filter (same object) |> List.head |> Maybe.withDefault object |> Just


{-| Even when orders changed one of them.
-}
same : Object -> Object -> Bool
same one other =
    case ( one, other ) of
        ( Planet planet, Planet present ) ->
            planet.id == present.id

        ( Fleet fleet, Fleet present ) ->
            fleet.owner == present.owner && fleet.number == present.number

        ( Packet packet, Packet present ) ->
            packet.owner == present.owner && packet.number == present.number

        ( Salvage salvage, Salvage present ) ->
            salvage.owner == present.owner && salvage.number == present.number

        ( Minefield field, Minefield present ) ->
            field.owner == present.owner && field.number == present.number

        _ ->
            one == other


{-| Everything at this place.
-}
at : Point -> Turn -> List Object
at place turn =
    List.filter (\object -> position object == place) (all turn)


{-| Everything at the place that is the nearest to this point of the screen, if it is within `reach` pixels.
-}
near : Float -> Viewport -> ( Float, Float ) -> Turn -> List Object
near reach viewport ( x, y ) turn =
    let
        distance object =
            let
                ( ox, oy ) =
                    Viewport.toScreen viewport (position object)
            in
            sqrt ((ox - x) ^ 2 + (oy - y) ^ 2)

        closer object best =
            let
                d =
                    distance object
            in
            case best of
                Just ( bestDistance, _ ) ->
                    if d < bestDistance then
                        Just ( d, object )

                    else
                        best

                Nothing ->
                    if d <= reach then
                        Just ( d, object )

                    else
                        Nothing
    in
    case List.foldl closer Nothing (all turn) of
        Just ( _, object ) ->
            at (position object) turn

        Nothing ->
            []


{-| The first planet of the player, or their first fleet when that planet is already selected.
-}
first : Maybe Object -> Turn -> Maybe Object
first selected turn =
    let
        mine list =
            list |> List.filter (\( owner, _ ) -> owner == Just turn.player) |> List.head |> Maybe.map Tuple.second

        planet =
            mine (List.map (\item -> ( item.owner, Planet item )) turn.planets)

        fleet =
            mine (List.map (\item -> ( Just item.owner, Fleet item )) turn.fleets)
    in
    if planet == Nothing || (planet == selected && fleet /= Nothing) then
        fleet

    else
        planet


{-| A second click on a place gives the orders to an object of the player there: the planet first, then each fleet.
Nothing when the player has nothing there.
-}
command : Int -> Maybe Object -> List Object -> Maybe Object
command player commanded =
    List.filter (isOf player) >> next commanded


isOf : Int -> Object -> Bool
isOf player object =
    case object of
        Planet planet ->
            planet.owner == Just player

        Fleet fleet ->
            fleet.owner == player

        _ ->
            False


isPlanet : Object -> Bool
isPlanet object =
    case object of
        Planet _ ->
            True

        _ ->
            False


isFleet : Object -> Bool
isFleet object =
    case object of
        Fleet _ ->
            True

        _ ->
            False


{-| A packet or a salvage.
-}
isMinerals : Object -> Bool
isMinerals object =
    case object of
        Packet _ ->
            True

        Salvage _ ->
            True

        _ ->
            False


{-| The object after the selected one, or the first: clicking again on a place goes through all that is
there.
-}
next : Maybe Object -> List Object -> Maybe Object
next selected objects =
    let
        after list =
            case list of
                current :: rest ->
                    if Just current == selected then
                        List.head rest

                    else
                        after rest

                [] ->
                    Nothing
    in
    case after objects of
        Just object ->
            Just object

        Nothing ->
            List.head objects
