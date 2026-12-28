module FindTest exposing (suite)

import Example
import Expect
import Find
import Json.Decode as Decode
import Map.Object as Object exposing (Object)
import Report
import Route
import Test exposing (Test, describe, test)
import Turn exposing (Turn)


withTurn : (Turn -> Expect.Expectation) -> (() -> Expect.Expectation)
withTurn check () =
    case Decode.decodeString Turn.decoder Example.turn of
        Ok turn ->
            check turn

        Err error ->
            Expect.fail (Decode.errorToString error)


mine : Turn -> List Turn.Fleet
mine turn =
    List.filter (\fleet -> fleet.owner == turn.player) turn.fleets


suite : Test
suite =
    describe "Find"
        [ test "a planet by its name, in any case" <|
            withTurn
                (\turn ->
                    turn.planets
                        |> List.map (\planet -> Find.search turn (" " ++ String.toUpper planet.name ++ " "))
                        |> Expect.equal (List.map (Object.Planet >> Just) turn.planets)
                )
        , test "a fleet of the player by its number" <|
            withTurn
                (\turn ->
                    mine turn
                        |> List.concatMap (\fleet -> [ "Fleet #", "fleet ", "#", "# ", "" ] |> List.map (\before -> Find.search turn (before ++ String.fromInt (fleet.number + 1))))
                        |> Expect.equal (mine turn |> List.concatMap (Object.Fleet >> Just >> List.repeat 5))
                )
        , test "a fleet by its full name" <|
            withTurn
                (\turn ->
                    mine turn |> List.take 1 |> List.map (.name >> Find.search turn) |> Expect.equal (mine turn |> List.take 1 |> List.map (Object.Fleet >> Just))
                )
        , test "the beginning of the name of a planet" <|
            withTurn
                (\turn ->
                    let
                        beginning =
                            turn.planets |> List.head |> Maybe.map (.name >> String.left 3) |> Maybe.withDefault "" |> String.toLower
                    in
                    turn.planets
                        |> List.filter (.name >> String.toLower >> String.startsWith beginning)
                        |> List.head
                        |> Maybe.map Object.Planet
                        |> Expect.equal (Find.search turn beginning)
                )
        , test "nothing for something else" <|
            withTurn (\turn -> [ "", "  ", "nowhere at all", "#0", "#9999" ] |> List.filterMap (Find.search turn) |> Expect.equal [])
        , test "from a starbase to the next one, without end" <|
            withTurn
                (\turn ->
                    let
                        bases =
                            turn.planets |> List.filter (\planet -> planet.owner == Just turn.player && (planet.economy |> Maybe.andThen .starbase |> Maybe.andThen .dock) /= Nothing)

                        go choose times from =
                            List.foldl (\_ -> Maybe.andThen (Report.starbases turn >> choose)) (Just from) (List.range 1 times)
                    in
                    bases
                        |> List.map (Object.Planet >> go Tuple.second (List.length bases))
                        |> Expect.equal
                            (if List.length bases == 1 then
                                [ Nothing ]

                             else
                                List.map (Object.Planet >> Just) bases
                            )
                )
        , test "the warp of the next leg goes from 0 to the stargate" <|
            withTurn
                (\turn ->
                    let
                        warps by =
                            mine turn
                                |> List.filter (.route >> List.isEmpty >> not)
                                |> List.take 1
                                |> List.filterMap (Route.edit turn 0 (Route.StepWarp by))
                                |> List.concatMap (.route >> .legs >> List.take 1)
                                |> List.map (\leg -> ( leg.warp, leg.stargate ))
                    in
                    ( warps 20, warps -20 ) |> Expect.equal ( [ ( 0, True ) ], [ ( 0, False ) ] )
                )
        ]
