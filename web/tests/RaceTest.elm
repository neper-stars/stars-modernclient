module RaceTest exposing (suite)

import Example
import Expect
import Json.Decode as Decode
import Race
import Test exposing (Test, describe, test)
import Test.Html.Query as Query
import Test.Html.Selector exposing (containing, tag, text)
import Turn


suite : Test
suite =
    describe "Race"
        [ test "tells how many planets are habitable, as the original" <|
            \() ->
                List.map Race.oddsText [ 0, 1, 5 ]
                    |> Expect.equal
                        [ "All planets will be habitable to your race."
                        , "Virtually all planets will be habitable to your race."
                        , "You can expect that 1 in 5 planets will be habitable to your race."
                        ]
        , test "shows the race of the player" <|
            \() ->
                case Decode.decodeString Turn.decoder Example.turn of
                    Ok turn ->
                        Race.view turn
                            |> Query.fromHtml
                            |> Expect.all
                                [ Query.has [ text turn.race.primaryTrait.name, text "Primary Racial Trait" ]
                                , Query.findAll [ tag "tr", containing [ text "Immune" ] ]
                                    >> Query.count
                                        (Expect.equal ([ turn.race.gravity, turn.race.temperature, turn.race.radiation ] |> List.filter ((==) Nothing) |> List.length))
                                ]

                    Err problem ->
                        Expect.fail (Debug.toString problem)
        ]
