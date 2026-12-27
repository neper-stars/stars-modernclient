module FleetsTest exposing (suite)

import Draft
import Example
import Expect exposing (Expectation)
import Json.Decode as Decode
import Json.Encode as Encode
import MergeFleets
import Order exposing (Order(..))
import ShipTransfer
import Test exposing (Test, describe, test)
import Turn exposing (Fleet, Turn)


{-| With two fleets of the player at the same place: number 0 with these ships of the designs 1 and 2, and number 2.
-}
withFleets : ( Int, Int ) -> ( Int, Int ) -> (Turn -> Fleet -> Fleet -> Expectation) -> Expectation
withFleets first second check =
    case Decode.decodeString Turn.decoder Example.turn of
        Ok turn ->
            case List.filter (.owner >> (==) turn.player) turn.fleets of
                fleet :: _ ->
                    let
                        with number ( a, b ) =
                            { fleet
                                | number = number
                                , ships = a + b
                                , composition =
                                    fleet.composition |> List.take 1 |> List.concatMap (\one -> [ { one | design = 1, ships = a }, { one | design = 2, ships = b } ]) |> List.filter (.ships >> (<) 0)
                            }
                    in
                    check { turn | fleets = [ with 0 first, with 2 second ] } (with 0 first) (with 2 second)

                [] ->
                    Expect.fail "no fleet"

        Err error ->
            Expect.fail (Decode.errorToString error)


ones : Int -> List { design : Int, ships : Int }
ones count =
    [ { design = 1, ships = count } ]


transfer : String -> ( Int, Int ) -> ( Int, Int ) -> Bool -> List ( Int, Int ) -> Maybe (List Order) -> Test
transfer name first second toNew gets expected =
    test name <|
        \() ->
            withFleets first
                second
                (\turn left right ->
                    let
                        other =
                            if toNew then
                                Nothing

                            else
                                Just right
                    in
                    gets
                        |> List.foldl (\( design, count ) -> ShipTransfer.update (ShipTransfer.Set design count)) (ShipTransfer.init turn left other)
                        |> ShipTransfer.orders
                        |> Expect.equal expected
                )


suite : Test
suite =
    describe "Fleets"
        [ describe "ship transfer"
            [ transfer "ships go to a new fleet, with the lowest free number" ( 3, 0 ) ( 1, 0 ) True [ ( 1, -2 ) ] (Just [ MoveShips { from = 0, to = 1, ships = ones 2 } ])
            , transfer "a new fleet cannot take all the ships" ( 3, 0 ) ( 1, 0 ) True [ ( 1, -9 ) ] Nothing
            , transfer "nothing is chosen yet" ( 3, 0 ) ( 1, 0 ) True [] Nothing
            , transfer "all the ships can go to another fleet" ( 3, 0 ) ( 1, 0 ) False [ ( 1, -9 ) ] (Just [ MoveShips { from = 0, to = 2, ships = ones 3 } ])
            , transfer "a fleet that gives all its ships gets the others first"
                ( 3, 0 )
                ( 0, 2 )
                False
                [ ( 1, -3 ), ( 2, 1 ) ]
                (Just [ MoveShips { from = 2, to = 0, ships = [ { design = 2, ships = 1 } ] }, MoveShips { from = 0, to = 2, ships = ones 3 } ])
            , transfer "two fleets cannot exchange all their ships" ( 3, 0 ) ( 0, 2 ) False [ ( 1, -3 ), ( 2, 2 ) ] Nothing
            ]
        , test "split all keeps one ship in the fleet" <|
            \() ->
                withFleets ( 2, 1 )
                    ( 1, 0 )
                    (\turn fleet _ ->
                        ShipTransfer.splitAll turn fleet
                            |> Expect.equal [ MoveShips { from = 0, to = 1, ships = ones 1 }, MoveShips { from = 0, to = 3, ships = [ { design = 2, ships = 1 } ] } ]
                    )
        , test "a merge with the only other fleet needs no choice" <|
            \() ->
                withFleets ( 2, 1 ) ( 1, 0 ) (\turn fleet _ -> MergeFleets.init turn fleet |> Maybe.map MergeFleets.orders |> Expect.equal (Just [ MergeFleets { into = 0, fleets = [ 2 ] } ]))
        , test "a new route takes the place of the older one, but not from before a split" <|
            \() ->
                let
                    route repeat =
                        ChangeRoute { fleet = 0, here = Nothing, legs = [], repeat = repeat }

                    split =
                        MoveShips { from = 0, to = 1, ships = ones 1 }

                    name =
                        RenameFleet { fleet = 0, name = "Scouts" }
                in
                [ [ route False, name, route True ], [ route False, split, route True, name, route False ] ]
                    |> List.map (List.foldl (List.singleton >> Draft.give) Draft.empty >> Draft.orders)
                    |> Expect.equal [ [ name, route True ], [ route False, split, name, route False ] ]
        , test "the orders are saved and read again" <|
            \() ->
                let
                    orders =
                        [ RenameFleet { fleet = 3, name = "Scouts" }, MoveShips { from = 0, to = 1, ships = ones 5 }, MergeFleets { into = 1, fleets = [ 4, 7 ] } ]
                in
                orders |> List.map (Order.encode >> Encode.encode 0 >> Decode.decodeString Order.decoder) |> Expect.equal (List.map Ok orders)
        ]
