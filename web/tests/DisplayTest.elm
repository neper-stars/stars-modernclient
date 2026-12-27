module DisplayTest exposing (suite)

import Choice
import Example
import Expect
import Format
import Json.Decode as Decode
import Map.Draw
import Settings exposing (Settings)
import Test exposing (Test, describe, test)
import Turn exposing (Relation(..), ShipClass(..), Turn)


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
        , test "age of a report" <|
            \() -> List.map Format.age [ 0, 1, 12 ] |> Expect.equal [ "current", "1 year old", "12 years old" ]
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
        , test "idle fleets: not those that move or lay mines, nor those of others that stand still" <|
            \() ->
                hiding (\settings -> { settings | idleOnly = True })
                    (names >> Expect.equal [ "Smaugarian Peeping Tom #1", "Smaugarian Peeping Tom #7", "Santa Maria #12" ])
        , test "filters my ships by design, and not those of others" <|
            \() ->
                hiding (Settings.chooseDesigns [ 0, 1, 2, 3, 4 ] (Choice.flip 4))
                    (Expect.all
                        [ mine >> Expect.equal [ "Medium Freighter #2", "Medium Freighter #5" ]
                        , .fleets >> List.length >> Expect.equal 9
                        ]
                    )
        , test "filters the ships of others by class, and not mine" <|
            \() ->
                hiding (Settings.chooseClasses [ Scout, Miner ] (Choice.flip Miner))
                    (Expect.all
                        [ mine >> List.length >> Expect.equal 7
                        , names >> List.member "Mini-Miner #6" >> Expect.equal True
                        , .fleets >> List.length >> Expect.equal 8
                        ]
                    )
        , test "counts the ships that pass the filter" <|
            \() ->
                let
                    settings =
                        Settings.init |> Settings.chooseDesigns [ 0, 1 ] (Choice.flip 0)
                in
                hiding identity
                    (\turn ->
                        turn.fleets
                            |> List.filter (\fleet -> fleet.owner == turn.player)
                            |> List.map (Settings.shipsShown settings turn)
                            |> Expect.equal [ 1, 0, 0, 0, 0, 2, 0 ]
                    )
        , test "choosing turns a filter on, hiding does not turn it off" <|
            \() ->
                let
                    chosen =
                        Settings.init |> Settings.chooseDesigns [ 0, 1 ] (Choice.flip 0)
                in
                [ Settings.init |> Settings.chooseDesigns [ 0, 1 ] (always Choice.none)
                , chosen
                , chosen |> Settings.chooseDesigns [ 0, 1 ] (Choice.flip 0)
                , Settings.init |> Settings.chooseDesigns [ 0, 1 ] Choice.invert
                ]
                    |> List.map .designFilter
                    |> Expect.equal [ False, True, True, True ]
        , test "all the designs include those of the next years, and none does not" <|
            \() ->
                [ Choice.all, Choice.invert Choice.none, Choice.flip 3 Choice.all, Choice.none, Choice.invert Choice.all ]
                    |> List.map (Choice.has 99)
                    |> Expect.equal [ True, True, True, False, False ]
        , test "minefields by relation" <|
            \() ->
                Expect.all
                    [ \() -> hiding (Settings.chooseMinefields (Choice.flip Self)) (.minefields >> Expect.equal [])
                    , \() -> hiding (Settings.chooseMinefields (Choice.flip Enemy)) (.minefields >> List.length >> Expect.equal 2)
                    ]
                    ()
        , test "minefields that are off come back with the only kind chosen, or with all" <|
            \() ->
                let
                    off =
                        Settings.init |> Settings.flip Settings.Minefields

                    none =
                        Settings.init |> Settings.chooseMinefields (always Choice.none)

                    kinds settings =
                        List.map (\relation -> settings.minefields && Choice.has relation settings.minefieldsOf) [ Self, Friend, Neutral, Enemy ]
                in
                [ off |> Settings.chooseMinefields (Choice.flip Friend), none, none |> Settings.flip Settings.Minefields ]
                    |> List.map kinds
                    |> Expect.equal [ [ False, True, False, False ], [ False, False, False, False ], [ True, True, True, True ] ]
        , test "percentage of the scanners" <|
            \() ->
                hiding (Settings.setScannerPercent 25)
                    (.scanners >> List.map (\{ range, penetrating } -> ( range, penetrating )) >> List.member ( 80, 40 ) >> Expect.equal True)
        , test "the percentage stays between 2 and 100, and changing it shows the scanners" <|
            \() ->
                let
                    off =
                        Settings.init |> Settings.flip Settings.Scanners
                in
                [ Settings.setScannerPercent 0 off, Settings.setScannerPercent 500 off ]
                    |> List.map (\settings -> ( settings.scannerPercent, settings.scanners ))
                    |> Expect.equal [ ( 2, True ), ( 100, False ) ]
        ]


names : Turn -> List String
names turn =
    List.map .name turn.fleets


mine : Turn -> List String
mine turn =
    turn.fleets |> List.filter (\fleet -> fleet.owner == turn.player) |> List.map .name
