module SummaryTest exposing (suite)

import Expect
import Settings
import Summary
import Test exposing (Test, describe, test)


suite : Test
suite =
    describe "Summary"
        [ test "the scale of the minerals has more numbers when there is more room" <|
            \() ->
                List.map (\width -> Summary.intervals width 5000) [ 0, 6, 8, 13, 17, 30 ]
                    |> Expect.equal [ 1, 2, 2, 4, 5, 10 ]
        , test "its numbers are round for each scale" <|
            \() ->
                List.map (\scale -> scale // Summary.intervals 13 scale) Settings.mineralScales
                    |> Expect.equal [ 20, 100, 500, 1250, 1250, 2500, 5000, 10000, 10000 ]
        ]
