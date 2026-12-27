module ShipTransfer exposing (Msg(..), State, init, orders, splitAll, update, view)

{-| Ships that go from a fleet to another one, or to a new one (the dialog "Ship Transfer" of the original).
-}

import Dialog
import Dict exposing (Dict)
import Exchange
import Html exposing (Html, div, span, text)
import Html.Attributes exposing (class)
import Order exposing (Order)
import Turn exposing (Fleet, Turn)


{-| `gets` is what the left fleet gets of each design, negative for what it gives.
-}
type alias State =
    { left : Side
    , right : Side
    , isNew : Bool
    , designs : List { design : Int, name : String }
    , gets : Dict Int Int
    }


type alias Side =
    { number : Int
    , name : String
    , ships : Dict Int Int
    }


type Msg
    = Set Int Int


{-| Without another fleet, the ships go to a new one.
-}
init : Turn -> Fleet -> Maybe Fleet -> State
init turn fleet other =
    let
        side { number, name, composition } =
            { number = number, name = name, ships = composition |> List.map (\{ design, ships } -> ( design, ships )) |> Dict.fromList }

        names =
            fleet.composition
                ++ (other |> Maybe.map .composition |> Maybe.withDefault [])
                |> List.map (\{ design, name } -> ( design, name ))
                |> Dict.fromList
    in
    { left = side fleet
    , right =
        case other of
            Just present ->
                side present

            Nothing ->
                let
                    number =
                        freeNumbers turn |> List.head |> Maybe.withDefault 0
                in
                { number = number, name = "Fleet #" ++ String.fromInt (number + 1), ships = Dict.empty }
    , isNew = other == Nothing
    , designs = Dict.toList names |> List.map (\( design, name ) -> { design = design, name = name })
    , gets = Dict.empty
    }


{-| New fleets get the lowest numbers that no fleet of the player has. The list is long enough for the ships of any fleet that
is split: see splitAll.
-}
freeNumbers : Turn -> List Int
freeNumbers turn =
    let
        ours =
            turn.fleets |> List.filter (.owner >> (==) turn.player)

        used =
            ours |> List.map (\{ number } -> ( number, () )) |> Dict.fromList
    in
    List.range 0 (List.length ours + List.sum (List.map .ships ours))
        |> List.filter (\number -> not (Dict.member number used))


countIn : Int -> Dict Int Int -> Int
countIn design =
    Dict.get design >> Maybe.withDefault 0


update : Msg -> State -> State
update (Set design gets) state =
    { state | gets = Dict.insert design (clamp -(countIn design state.left.ships) (countIn design state.right.ships) gets) state.gets }


{-| Nothing when the player did not choose something possible: a new fleet needs a ship, and the first one must keep one.
Ships that go both ways need two orders, and a fleet without any ship is lost before it gets the others.
-}
orders : State -> Maybe (List Order)
orders { left, right, isNew, gets } =
    let
        given =
            gets |> Dict.filter (\_ count -> count < 0) |> Dict.map (\_ count -> -count)

        taken =
            gets |> Dict.filter (\_ count -> count > 0)

        total =
            Dict.values >> List.sum

        move from to ships =
            if Dict.isEmpty ships then
                []

            else
                [ Order.MoveShips { from = from.number, to = to.number, ships = Dict.toList ships |> List.map (\( design, count ) -> { design = design, ships = count }) } ]

        empties side ships =
            total ships == total side.ships
    in
    if Dict.isEmpty given && Dict.isEmpty taken then
        Nothing

    else if not (empties left given) then
        Just (move left right given ++ move right left taken)

    else if isNew || empties right taken then
        Nothing

    else
        Just (move right left taken ++ move left right given)


{-| One ship stays, and each other one gets its own fleet.
-}
splitAll : Turn -> Fleet -> List Order
splitAll turn fleet =
    let
        leaving =
            fleet.composition |> List.concatMap (\{ design, ships } -> List.repeat ships design) |> List.drop 1
    in
    List.map2 (\design number -> Order.MoveShips { from = fleet.number, to = number, ships = [ { design = design, ships = 1 } ] }) leaving (freeNumbers turn)


type alias Config msg =
    { change : Msg -> msg
    , ok : msg
    , cancel : msg
    }


view : Config msg -> State -> Html msg
view { change, ok, cancel } state =
    let
        line { design, name } =
            let
                now =
                    countIn design state.gets

                side sign { ships } fleet =
                    { name = fleet, amount = String.fromInt (countIn design ships + sign * now) }
            in
            Exchange.view (Set design >> change)
                { name = name
                , color = ""
                , left = side 1 state.left state.left.name
                , right = side -1 state.right state.right.name
                , now = now
                , least = -(countIn design state.left.ships)
                , most = countIn design state.right.ships
                }
    in
    Dialog.view { title = "Ship Transfer", cancel = cancel }
        [ div [ class "grid grid-cols-2 gap-4 font-bold" ]
            [ span [] [ text state.left.name ], span [ class "text-right" ] [ text state.right.name ] ]
        , div [ class "grid gap-x-2 gap-y-1 items-center grid-cols-[auto_auto_auto_1fr_auto_auto]" ] (List.concatMap line state.designs)
        , Dialog.buttons { ok = orders state |> Maybe.map (always ok), cancel = cancel }
        ]
