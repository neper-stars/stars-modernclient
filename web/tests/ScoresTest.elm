module ScoresTest exposing (suite)

import Expect
import Scores
import Test exposing (Test, describe, test)
import Turn exposing (ConditionKind(..))


suite : Test
suite =
    describe "Scores"
        [ test "the timeline shows a century at most, with labels every 5 or 10 years" <|
            \() ->
                List.map Scores.years [ 2400, 2405, 2406, 2451, 2480, 2500, 2530 ]
                    |> Expect.equal
                        [ { first = 2400, span = 5, step = 5 }
                        , { first = 2400, span = 5, step = 5 }
                        , { first = 2400, span = 10, step = 5 }
                        , { first = 2400, span = 60, step = 10 }
                        , { first = 2400, span = 80, step = 10 }
                        , { first = 2400, span = 100, step = 10 }
                        , { first = 2430, span = 100, step = 10 }
                        ]
        , test "the amounts have about ten lines" <|
            \() ->
                List.map Scores.scale [ [], [ 3, 12 ], [ 143 ], [ 30000, 20 ] ]
                    |> Expect.equal [ { most = 5, step = 1 }, { most = 12, step = 1 }, { most = 143, step = 25 }, { most = 30000, step = 2500 } ]
        , test "the conditions have the words of the original" <|
            \() ->
                [ Scores.conditionText { kind = AttainTech, chosen = True, value = 22, fields = 4 }
                , Scores.conditionText { kind = ExceedSecond, chosen = True, value = 100, fields = 0 }
                ]
                    |> Expect.equal [ "Attains Tech 22 in 4 fields.", "Exceeds second place score by 100%." ]
        ]
