module TurnTest exposing (suite)

import Example
import Expect
import Json.Decode as Decode
import Test exposing (Test, describe, test)
import Turn exposing (Goto(..), PlanetId(..))


suite : Test
suite =
    describe "Turn.decoder"
        [ test "reads the example written by the engine" <|
            \() ->
                case Decode.decodeString Turn.decoder Example.turn of
                    Ok turn ->
                        Expect.all
                            [ .id >> String.length >> Expect.equal 16
                            , .game >> Expect.equal "Minefield01"
                            , .year >> Expect.equal 2480
                            , .player >> Expect.equal 0
                            , .planets >> List.length >> Expect.equal 32
                            , .planets >> List.filter (\p -> p.owner == Just 0) >> List.length >> Expect.equal 13
                            , .planets
                                >> List.head
                                >> Expect.equal
                                    (Just
                                        { position = { x = 1013, y = 1371 }
                                        , id = PlanetId 0
                                        , name = "Radium"
                                        , owner = Nothing
                                        , homeworld = False
                                        , starbase = False
                                        , starbaseDesign = ""
                                        , starbaseId = Nothing
                                        , population = 0
                                        , maxPopulation = 0
                                        , defensesSeen = Nothing
                                        , value = Nothing
                                        , terraformed = Nothing
                                        , environment = Nothing
                                        , original = Nothing
                                        , concentration = Nothing
                                        , surface = Nothing
                                        , reported = Nothing
                                        , mined = Nothing
                                        , installations = Nothing
                                        , economy = Nothing
                                        }
                                    )
                            , .fleets >> List.length >> Expect.equal 14
                            , .messages
                                >> List.head
                                >> Expect.equal
                                    (Just { text = "You have built 3 factories on Sparta.", from = Nothing, to = Nothing, goto = Just (GotoPlanet (PlanetId 12)), topic = 53, filtered = False })
                            , .minefields >> List.map .radius >> Expect.equal [ 79, 54 ]
                            , \t -> Turn.playerName t 1 |> Expect.equal "Halflings"
                            , \t -> [ 0, 9 ] |> List.map (Turn.relation t) |> Expect.equal [ Turn.Self, Turn.Neutral ]
                            ]
                            turn

                    Err error ->
                        Expect.fail (Decode.errorToString error)
        , test "refuses another version" <|
            \() ->
                Decode.decodeString Turn.decoder (String.replace "\"schema\":" "\"schema\":9" Example.turn)
                    |> Expect.err
        ]
