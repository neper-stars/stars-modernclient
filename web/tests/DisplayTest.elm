module DisplayTest exposing (suite)

import Example
import Expect
import Format
import Json.Decode as Decode
import Map.Draw
import Settings exposing (Settings)
import Test exposing (Test, describe, test)
import Turn exposing (Turn)


hiding : (Settings -> Settings) -> (Turn -> Expect.Expectation) -> Expect.Expectation
hiding change check =
    case Decode.decodeString Turn.decoder Example.turn of
        Ok turn ->
            check (Settings.shown (change Settings.init) turn)

        Err error ->
            Expect.fail (Decode.errorToString error)


suite : Test
suite =
    describe "Display"
        [ test "gravity, as the original displays it" <|
            \() ->
                [ 0, 50, 75, 83, 87, 100 ]
                    |> List.map Format.gravity
                    |> Expect.equal [ "0.12g", "1.00g", "2.00g", "3.92g", "4.88g", "8.00g" ]
        , test "temperature and radiation" <|
            \() ->
                [ Format.temperature 66, Format.temperature 21, Format.radiation 23 ]
                    |> Expect.equal [ "64°C", "-116°C", "23mR" ]
        , test "thousands" <|
            \() ->
                [ 0, 999, 1000, 1234567, -2500 ]
                    |> List.map Format.number
                    |> Expect.equal [ "0", "999", "1,000", "1,234,567", "-2,500" ]
        , test "size of the planets in the value view" <|
            \() ->
                [ 0, 10, 11, 100, -4, -5, -45 ]
                    |> List.map Map.Draw.valueRadius
                    |> Expect.equal [ 2, 2, 3, 10, 2, 3, 10 ]
        , test "size of the planets in the population view" <|
            \() ->
                [ ( 1, 0 ), ( 1, 134000 ), ( 2, 0 ), ( 2, 2500 ), ( 2, 134000 ), ( 2, 5000000 ) ]
                    |> List.map (\( scale, people ) -> Map.Draw.populationRadius scale people)
                    |> Expect.equal [ 1, 5, 2, 3, 9, 21 ]
        , test "nothing is hidden at first" <|
            \() ->
                hiding identity
                    (Expect.all
                        [ .fleets >> List.length >> Expect.equal 14
                        , .minefields >> List.length >> Expect.equal 2
                        , .scanners >> List.isEmpty >> Expect.equal False
                        ]
                    )
        , test "hides scanners and minefields" <|
            \() ->
                hiding (\settings -> { settings | scanners = False, minefields = False })
                    (Expect.all [ .scanners >> Expect.equal [], .minefields >> Expect.equal [] ])
        , test "only hides the player's own fleets that are going somewhere" <|
            \() ->
                hiding (\settings -> { settings | idleOnly = True })
                    (\turn ->
                        turn.fleets
                            |> List.map (\fleet -> ( fleet.owner == turn.player, List.isEmpty fleet.route ))
                            |> Expect.all
                                [ List.member ( True, False ) >> Expect.equal False
                                , List.member ( True, True ) >> Expect.equal True
                                , List.member ( False, True ) >> Expect.equal True
                                ]
                    )
        ]
