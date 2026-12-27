module PopulationTest exposing (suite)

import Example
import Expect
import Json.Decode as Decode
import Population
import Test exposing (Test, describe, test)
import Turn exposing (Planet, Turn)


suite : Test
suite =
    describe "Population"
        [ says "grows"
            (\_ planet -> planet)
            [ "Your population on Home is 100,000."
            , "Home will support a population of up to 1,000,000 of your colonists."
            , "Your population on Home will grow by 15,000 to 115,000 next year."
            ]
        , says "full"
            (\_ planet -> { planet | population = 1000000 } |> growing 0)
            [ "Your population on Home is 1,000,000.", "Home will support a population of up to 1,000,000 of your colonists." ]
        , says "too many people"
            (\_ planet -> { planet | population = 1200000 } |> growing -9600)
            [ "Your population on Home is 1,200,000."
            , "Home will support a population of up to 1,000,000 of your colonists."
            , "Approximately 9,600 of your colonists will die next year."
            ]
        , says "hostile"
            (\_ planet -> { planet | value = Just -45, maxPopulation = 50000 } |> growing -4500)
            [ "Your population on Home is 100,000."
            , "Home will kill off approximately 4.5% of your colonists each turn."
            , "Approximately 4,500 of your colonists will die next year."
            ]
        , says "nobody"
            (\_ planet -> { planet | owner = Nothing, economy = Nothing })
            [ "Home is uninhabited.", "If you were to colonize Home, it would support up to 1,000,000 of your colonists." ]
        , says "somebody else"
            (\turn planet -> { planet | owner = Just (turn.player + 1), economy = Nothing, value = Just -45, defensesSeen = Just 21 })
            [ "The enemy population on Home is approximately 100,000."
            , "Home will kill off approximately 4.5% of all colonists you settle on it every turn."
            , "Home has planetary defenses with approximately 21% coverage."
            ]
        , says "never scanned" (\_ planet -> { planet | value = Nothing }) []
        ]


growing : Int -> Planet -> Planet
growing growth planet =
    { planet | economy = planet.economy |> Maybe.map (\economy -> { economy | growth = growth }) }


says : String -> (Turn -> Planet -> Planet) -> List String -> Test
says name change sentences =
    test name <|
        \() ->
            case Decode.decodeString Turn.decoder Example.turn of
                Ok turn ->
                    turn.planets
                        |> List.filter (\planet -> planet.owner == Just turn.player)
                        |> List.take 1
                        |> List.map
                            (\planet ->
                                { planet | name = "Home", population = 100000, maxPopulation = 1000000, value = Just 100 }
                                    |> growing 15000
                                    |> change turn
                                    |> Population.describe turn
                            )
                        |> Expect.equal [ sentences ]

                Err error ->
                    Expect.fail (Decode.errorToString error)
