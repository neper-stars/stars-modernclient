module ResearchTest exposing (suite)

import Dict
import Expect
import Research
import TechnologiesTest
import Test exposing (Test, describe, test)


suite : Test
suite =
    describe "Research"
        [ test "the benefits are what only this field misses, the nearest first" <|
            \() ->
                let
                    fields =
                        [ { name = "energy", level = 3, needed = Just 188, years = Just 3 }
                        , { name = "weapons", level = 5, needed = Just 390, years = Just 5 }
                        ]

                    technology name levels =
                        { empty | name = name, levels = Dict.fromList levels }

                    useless =
                        technology "of other races" [ ( "energy", 4 ) ]

                    empty =
                        TechnologiesTest.technology "" "" (Just 1)
                in
                Research.benefits fields
                    "energy"
                    [ technology "far" [ ( "energy", 10 ), ( "weapons", 5 ) ]
                    , technology "near" [ ( "energy", 4 ) ]
                    , { useless | useful = False }
                    , technology "known" [ ( "energy", 3 ) ]
                    , technology "of two fields" [ ( "energy", 4 ), ( "weapons", 6 ) ]
                    , technology "of the other" [ ( "weapons", 6 ) ]
                    ]
                    |> Expect.equal [ { name = "near", level = 4, away = 1 }, { name = "far", level = 10, away = 7 } ]
        , test "the time has the words of the original" <|
            \() ->
                [ ( Just 0, Just 1 ), ( Just 188, Just 3 ), ( Just 10, Nothing ), ( Nothing, Nothing ) ]
                    |> List.map (\( needed, years ) -> Research.timeText { name = "energy", level = 3, needed = needed, years = years })
                    |> Expect.equal [ "1 year", "3 years", "Never", "Maxed Out" ]
        ]
