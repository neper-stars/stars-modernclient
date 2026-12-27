module CommandTest exposing (suite)

import Example
import Expect
import Format
import Json.Decode as Decode
import Map.Object as Object exposing (Object)
import Orders
import Report
import Test exposing (Test, describe, test)
import Turn exposing (Turn)
import ZipOrders


withTurn : (Turn -> Expect.Expectation) -> Expect.Expectation
withTurn check =
    case Decode.decodeString Turn.decoder Example.turn of
        Ok turn ->
            check turn

        Err error ->
            Expect.fail (Decode.errorToString error)


gates : Turn -> List Object
gates =
    Object.at { x = 1289, y = 1239 }


suite : Test
suite =
    describe "What receives the orders"
        [ test "a second click goes over what the player has there, and never to the others" <|
            \() ->
                withTurn
                    (\turn ->
                        let
                            click commanded =
                                Object.command turn.player commanded (gates turn)
                        in
                        [ click Nothing, click (click Nothing), click (click (click Nothing)) ]
                            |> List.map (Maybe.map (Object.name turn))
                            |> Expect.equal [ Just "Gates", Just "Santa Maria #12", Just "Gates" ]
                    )
        , test "without anything of the player, nothing receives the orders" <|
            \() ->
                withTurn (\turn -> Object.at { x = 1150, y = 1176 } turn |> Object.command turn.player Nothing |> Maybe.map (Object.name turn) |> Expect.equal Nothing)
        , test "Prev and Next follow the report, without end" <|
            \() ->
                withTurn
                    (\turn ->
                        let
                            follow count object =
                                if count == 0 then
                                    []

                                else
                                    case Report.neighbours ZipOrders.init turn Report.init object |> Tuple.second of
                                        Just next ->
                                            Object.name turn next :: follow (count - 1) next

                                        Nothing ->
                                            []

                            names =
                                gates turn |> List.take 1 |> List.concatMap (follow 13)

                            sorted =
                                List.sortBy String.toLower names
                        in
                        Expect.all
                            [ List.length >> Expect.equal 13
                            , List.reverse >> List.head >> Expect.equal (Just "Gates")
                            , \list -> Expect.equal sorted (List.drop 12 list ++ List.take 12 list |> List.sortBy String.toLower)
                            , \list -> List.map2 Tuple.pair list (List.drop 1 list) |> List.filter (\( a, b ) -> String.toLower a > String.toLower b) |> List.length |> Expect.equal 1
                            ]
                            names
                    )
        , test "the time to a waypoint counts all the flights" <|
            \() ->
                withTurn
                    (\turn ->
                        turn.fleets
                            |> List.filter (\fleet -> fleet.number == 1 && fleet.owner == turn.player)
                            |> List.concatMap (\fleet -> [ Orders.timeTo 1 fleet, Orders.timeTo 2 fleet ])
                            |> Expect.equal [ "1 year", "9 years" ]
                    )
        , test "distances have two decimals" <|
            \() ->
                [ Format.distance { x = 0, y = 0 } { x = 3, y = 4 }, Format.distance { x = 0, y = 0 } { x = 1, y = 20 } ]
                    |> Expect.equal [ "5.00 l.y.", "20.02 l.y." ]
        ]
