module Cargo exposing (Msg(..), State, init, limits, orders, update, view)

{-| The dialog where a fleet gives cargo to a planet or to another fleet, or takes it (TransferDlg in shipui.c of the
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
import Turn exposing (Cargo, CargoKind(..), Fleet, Target, Turn)


{-| `load` is what the fleet takes, negative for what it gives.
-}
type alias State =
    { fleet : Int
    , with : Target
    , left : Side
    , right : Side
    , kinds : List CargoKind
    , load : Cargo
    }


{-| Before the transfer. `room` is what a fleet can carry, nothing for a planet: it has no limit. Nobody takes the cargo of
another player.
-}
type alias Side =
    { name : String
    , has : Cargo
    , room : Maybe { cargo : Int, fuel : Int }
    , takeable : Bool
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
                |> Maybe.map (\left -> { fleet = fleet.number, with = Route.targetOf object, left = left, right = right, kinds = kinds, load = none })
    in
    case object of
        Object.Planet planet ->
            let
                isMine =
                    planet.owner == Just turn.player
            in
            if (fleet.orders |> Maybe.map .cargoCapacity |> Maybe.withDefault 0) == 0 then
                Nothing

            else
                state
                    { name = planet.name
                    , has =
                        { none
                            | minerals = planet.surface |> Maybe.withDefault none.minerals
                            , colonists =
                                if isMine then
                                    planet.population

                                else
                                    0
                        }
                    , room = Nothing
                    , takeable = isMine || planet.owner == Nothing
                    }
                    (if isMine then
                        [ Ironium, Boranium, Germanium, Colonists ]

                     else
                        [ Ironium, Boranium, Germanium ]
                    )

        Object.Fleet other ->
            if other.owner == turn.player && other.number /= fleet.number then
                fleetSide other |> Maybe.andThen (\right -> state right [ Fuel, Ironium, Boranium, Germanium, Colonists ])

            else
                Nothing

        _ ->
            Nothing


none : Cargo
none =
    { minerals = { ironium = 0, boranium = 0, germanium = 0 }, colonists = 0, fuel = 0 }


fleetSide : Fleet -> Maybe Side
fleetSide fleet =
    Maybe.map2 (\cargo { cargoCapacity, fuelCapacity } -> { name = fleet.name, has = cargo, room = Just { cargo = cargoCapacity, fuel = fuelCapacity }, takeable = True })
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
        if right.takeable then
            min (amountOf kind right.has) (now + (free left (used load) |> Maybe.withDefault 0))

        else
            0
    }


update : Msg -> State -> State
update (Set kind amount) state =
    let
        { least, most } =
            limits kind state
    in
    { state | load = withAmount kind (amount |> min most |> max least) state.load }


orders : State -> List Order
orders { fleet, with, load } =
    if load == none then
        []

    else
        [ Order.TransferCargo { fleet = fleet, with = with, load = load } ]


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
