module Cargo exposing (Giver(..), Msg(..), State, init, jettison, limits, ofPlanet, orders, update, view)

{-| The dialog where a fleet gives cargo to a planet, to another fleet, to a mineral packet or to a salvage, or takes it, where
it throws cargo away, and where a planet gives to a fleet of another player (TransferDlg in shipui.c of the
original, with the limits of ChgCargo in ship.c).
-}

import Dialog
import Exchange
import Format exposing (number)
import Html exposing (Html, div, span, text)
import Html.Attributes exposing (class)
import Map.Object as Object exposing (Object)
import Order exposing (Order)
import Orders
import Pane
import Route
import Turn exposing (Cargo, CargoKind(..), Fleet, Planet, PlanetId, Target, TargetKind(..), Turn)


type Giver
    = FleetGives Int
    | PlanetGives PlanetId


{-| `load` is what the giver takes, negative for what it gives.
-}
type alias State =
    { from : Giver
    , with : Target
    , left : Side
    , right : Side
    , kinds : List CargoKind
    , load : Cargo
    }


{-| Before the transfer. `has` is only what the player sees, so what they can take. `room` is what a fleet can carry. It is
nothing for a planet, that has no limit, and for a fleet of another player, whose limit nobody knows: what is too much comes
back.
-}
type alias Side =
    { name : String
    , has : Cargo
    , room : Maybe { cargo : Int, fuel : Int }
    }


type Msg
    = Set CargoKind Int


{-| Nothing when these two cannot exchange anything.
-}
init : Turn -> Fleet -> Object -> Maybe State
init turn fleet object =
    let
        state right kinds =
            fleetSide fleet
                |> Maybe.map (\left -> { from = FleetGives fleet.number, with = Route.targetOf object, left = left, right = right, kinds = kinds, load = none })
    in
    case object of
        Object.Planet planet ->
            let
                isMine =
                    planet.owner == Just turn.player

                isOfOthers =
                    planet.owner /= Nothing && not isMine
            in
            if (fleet.orders |> Maybe.map .cargoCapacity |> Maybe.withDefault 0) == 0 then
                Nothing

            else
                state
                    { name = planet.name
                    , has =
                        { none
                            | minerals =
                                if isOfOthers && planet.reported /= Just turn.year then
                                    none.minerals

                                else
                                    planet.surface |> Maybe.withDefault none.minerals
                            , colonists =
                                if isMine then
                                    planet.population

                                else
                                    0
                        }
                    , room = Nothing
                    }
                    -- Colonists given to a planet of another player invade it
                    (if planet.owner == Nothing then
                        [ Ironium, Boranium, Germanium ]

                     else
                        [ Ironium, Boranium, Germanium, Colonists ]
                    )

        Object.Fleet other ->
            if other.owner /= turn.player then
                state { name = other.name, has = other.cargo |> Maybe.withDefault none, room = Nothing } [ Fuel, Ironium, Boranium, Germanium ]

            else if other.number /= fleet.number then
                fleetSide other |> Maybe.andThen (\right -> state right [ Fuel, Ironium, Boranium, Germanium, Colonists ])

            else
                Nothing

        Object.Packet { minerals, capacity } ->
            state { name = Object.name turn object, has = { none | minerals = minerals }, room = Just { cargo = capacity, fuel = 0 } } [ Ironium, Boranium, Germanium ]

        Object.Salvage { minerals, capacity } ->
            state { name = Object.name turn object, has = { none | minerals = minerals }, room = Just { cargo = capacity, fuel = 0 } } [ Ironium, Boranium, Germanium ]

        _ ->
            Nothing


{-| Not at a planet, nor where there are minerals in space. What was thrown there this year can be taken back, but not the
fuel.
-}
jettison : Turn -> Fleet -> Maybe State
jettison turn fleet =
    let
        isMinerals object =
            case object of
                Object.Planet _ ->
                    True

                _ ->
                    Object.isMinerals object

        thrown =
            turn.jettisoned |> List.filter (\one -> one.position == fleet.position) |> List.head |> Maybe.map .cargo |> Maybe.withDefault none
    in
    if Object.at fleet.position turn |> List.any isMinerals then
        Nothing

    else
        fleetSide fleet
            |> Maybe.map
                (\left ->
                    { from = FleetGives fleet.number
                    , with = { kind = ToSpace, owner = 0, number = 0, position = fleet.position }
                    , left = left
                    , right = { name = "Deep Space", has = { thrown | fuel = 0 }, room = Nothing }
                    , kinds = [ Fuel, Ironium, Boranium, Germanium, Colonists ]
                    , load = none
                    }
                )


{-| Only to a fleet of another player: ours take the cargo of our planets themselves.
-}
ofPlanet : Turn -> Planet -> Fleet -> Maybe State
ofPlanet turn planet fleet =
    if planet.owner == Just turn.player && fleet.owner /= turn.player && fleet.position == planet.position then
        planet.surface
            |> Maybe.map
                (\minerals ->
                    { from = PlanetGives planet.id
                    , with = Route.targetOf (Object.Fleet fleet)
                    , left = { name = planet.name, has = { none | minerals = minerals }, room = Nothing }
                    , right = { name = fleet.name, has = none, room = Nothing }
                    , kinds = [ Ironium, Boranium, Germanium ]
                    , load = none
                    }
                )

    else
        Nothing


none : Cargo
none =
    { minerals = { ironium = 0, boranium = 0, germanium = 0 }, colonists = 0, fuel = 0 }


fleetSide : Fleet -> Maybe Side
fleetSide fleet =
    Maybe.map2 (\cargo { cargoCapacity, fuelCapacity } -> { name = fleet.name, has = cargo, room = Just { cargo = cargoCapacity, fuel = fuelCapacity } })
        fleet.cargo
        fleet.orders


{-| In kT, or in mg for the fuel.
-}
amountOf : CargoKind -> Cargo -> Int
amountOf kind { minerals, colonists, fuel } =
    case kind of
        Ironium ->
            minerals.ironium

        Boranium ->
            minerals.boranium

        Germanium ->
            minerals.germanium

        Colonists ->
            colonists // 100

        Fuel ->
            fuel


withAmount : CargoKind -> Int -> Cargo -> Cargo
withAmount kind amount ({ minerals } as cargo) =
    case kind of
        Ironium ->
            { cargo | minerals = { minerals | ironium = amount } }

        Boranium ->
            { cargo | minerals = { minerals | boranium = amount } }

        Germanium ->
            { cargo | minerals = { minerals | germanium = amount } }

        Colonists ->
            { cargo | colonists = amount * 100 }

        Fuel ->
            { cargo | fuel = amount }


weight : Cargo -> Int
weight cargo =
    [ Ironium, Boranium, Germanium, Colonists ] |> List.map (\kind -> amountOf kind cargo) |> List.sum


{-| What the fleet can take, from the most that it gives to the most that it gets, with the rest of the load as it is.
-}
limits : CargoKind -> State -> { least : Int, most : Int }
limits kind { left, right, load } =
    let
        now =
            amountOf kind load

        used cargo =
            if kind == Fuel then
                cargo.fuel

            else
                weight cargo

        capacity room =
            if kind == Fuel then
                room.fuel

            else
                room.cargo

        -- A fleet can already have too much, after it lost ships
        free side loaded =
            side.room |> Maybe.map (\room -> capacity room - used side.has - loaded |> max 0)
    in
    { least =
        case free right -(used load) of
            Just room ->
                max -(amountOf kind left.has) (now - room)

            Nothing ->
                -(amountOf kind left.has)
    , most =
        min (amountOf kind right.has) (now + (free left (used load) |> Maybe.withDefault 0))
    }


update : Msg -> State -> State
update (Set kind amount) state =
    let
        { least, most } =
            limits kind state
    in
    { state | load = withAmount kind (amount |> min most |> max least) state.load }


orders : State -> List Order
orders { from, with, load } =
    case ( load == none, from ) of
        ( True, _ ) ->
            []

        ( False, FleetGives fleet ) ->
            [ Order.TransferCargo { fleet = fleet, with = with, load = load } ]

        ( False, PlanetGives planet ) ->
            [ Order.GiveMinerals
                { planet = planet
                , to = with
                , minerals = { ironium = -load.minerals.ironium, boranium = -load.minerals.boranium, germanium = -load.minerals.germanium }
                }
            ]


type alias Config msg =
    { change : Msg -> msg
    , ok : msg
    , cancel : msg
    }


view : Config msg -> State -> Html msg
view config state =
    Dialog.view { title = "Cargo Transfer", cancel = config.cancel }
        [ div [ class "grid grid-cols-2 gap-4 font-bold" ]
            [ span [] [ text state.left.name ], span [ class "text-right" ] [ text state.right.name ] ]
        , div [ class "grid gap-x-2 gap-y-1 items-center grid-cols-[auto_auto_auto_1fr_auto_auto]" ] (List.concatMap (viewKind config state) state.kinds)
        , div [ class "grid grid-cols-2 gap-4 opacity-70" ]
            [ div [] (viewRoom state.kinds 1 state.left state.load), div [ class "text-right" ] (viewRoom state.kinds -1 state.right state.load) ]
        , Dialog.buttons { ok = Just config.ok, cancel = config.cancel }
        ]


{-| How full a fleet is.
-}
viewRoom : List CargoKind -> Int -> Side -> Cargo -> List (Html msg)
viewRoom kinds sign { room, has } load =
    case room of
        Just { cargo, fuel } ->
            [ div [] [ text ("Cargo Hold: " ++ number (weight has + sign * weight load) ++ " of " ++ number cargo ++ "kT") ]
            , if List.member Fuel kinds then
                div [] [ text ("Fuel: " ++ number (has.fuel + sign * load.fuel) ++ " of " ++ number fuel ++ "mg") ]

              else
                text ""
            ]

        Nothing ->
            []


viewKind : Config msg -> State -> CargoKind -> List (Html msg)
viewKind { change } state kind =
    let
        now =
            amountOf kind state.load

        { least, most } =
            limits kind state

        side sign { name, has } =
            { name = name
            , amount =
                number (amountOf kind has + sign * now)
                    ++ (if kind == Fuel then
                            "mg"

                        else
                            "kT"
                       )
            }
    in
    Exchange.view (Set kind >> change)
        { name = Orders.cargoName kind
        , color = Pane.mineralText kind
        , left = side 1 state.left
        , right = side -1 state.right
        , now = now
        , least = least
        , most = most
        }
