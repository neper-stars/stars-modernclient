module Cargo exposing (Msg(..), State, init, limits, orders, update, view)

{-| The dialog where a fleet gives cargo to a planet or to another fleet, or takes it (TransferDlg in shipui.c of the
original, with the limits of ChgCargo in ship.c).
-}

import Dialog
import Format exposing (number)
import Html exposing (Html, button, div, input, span, text)
import Html.Attributes as Attributes exposing (attribute, class, disabled, type_, value)
import Html.Events exposing (on, onInput)
import Json.Decode as Decode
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
    = Move CargoKind Int
    | Set CargoKind Int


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
update msg state =
    let
        set kind amount =
            let
                { least, most } =
                    limits kind state
            in
            { state | load = withAmount kind (amount |> min most |> max least) state.load }
    in
    case msg of
        Move kind amount ->
            set kind (amountOf kind state.load + amount)

        Set kind amount ->
            set kind amount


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
        name =
            Orders.cargoName kind

        now =
            amountOf kind state.load

        { least, most } =
            limits kind state

        shown sign side =
            number (amountOf kind side.has + sign * now)
                ++ (if kind == Fuel then
                        "mg"

                    else
                        "kT"
                   )

        -- Each key makes the steps larger, as in the original
        arrow label sign useless =
            button
                [ type_ "button"
                , class "btn btn-sm px-2"
                , disabled useless
                , attribute "aria-label" (label ++ " " ++ name)
                , on "click"
                    (Decode.map2 (\shift ctrl -> change (Move kind (sign * step shift ctrl)))
                        (Decode.field "shiftKey" Decode.bool)
                        (Decode.field "ctrlKey" Decode.bool)
                    )
                ]
                [ text label ]
    in
    [ span [ class (Pane.mineralText kind) ] [ text name ]
    , span [ class "text-right tabular-nums", attribute "aria-label" (name ++ " of " ++ state.left.name) ] [ text (shown 1 state.left) ]
    , arrow "<-" 1 (now >= most)
    , input
        [ type_ "range"
        , class "range range-sm w-full"
        , attribute "aria-label" name
        , Attributes.min (String.fromInt -most)
        , Attributes.max (String.fromInt -least)
        , value (String.fromInt -now)
        , disabled (least == most)
        , onInput (String.toInt >> Maybe.withDefault -now >> negate >> Set kind >> change)
        ]
        []
    , arrow "->" -1 (now <= least)
    , span [ class "text-right tabular-nums", attribute "aria-label" (name ++ " of " ++ state.right.name) ] [ text (shown -1 state.right) ]
    ]


step : Bool -> Bool -> Int
step shift ctrl =
    case ( shift, ctrl ) of
        ( True, True ) ->
            1000

        ( False, True ) ->
            100

        ( True, False ) ->
            10

        ( False, False ) ->
            1
