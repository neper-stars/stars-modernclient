module TurnTest exposing (suite)

import Example
import Expect
import Json.Decode as Decode
import Test exposing (Test, describe, test)
import Turn exposing (PlanetId(..))


suite : Test
suite =
    describe "Turn.decoder"
        [ test "reads the example written by the engine" <|
            \() ->
                case Decode.decodeString Turn.decoder Example.turn of
                    Ok turn ->
                        Expect.all
                            [ .game >> Expect.equal "Minefield01"
                            , .year >> Expect.equal 2480
                            , .player >> Expect.equal 0
                            , .planets >> List.length >> Expect.equal 32
                            , .planets >> List.filter (\p -> p.owner == Just 0) >> List.length >> Expect.equal 13
                            , .planets
                                >> List.head
                                >> Expect.equal (Just { id = PlanetId 0, name = "Radium", x = 1013, y = 1371, owner = Nothing })
                            , .fleets >> List.length >> Expect.equal 14
                            ]
                            turn

                    Err error ->
                        Expect.fail (Decode.errorToString error)
        , test "refuses another version" <|
            \() ->
                Decode.decodeString Turn.decoder (String.replace "\"schema\":1" "\"schema\":2" Example.turn)
                    |> Expect.err
        ]
