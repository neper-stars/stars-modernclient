module AnswersTest exposing (suite)

{-| What neper answers, read as astrum does after our conversion.
-}

import Api.Decode as Astrum
import Api.Encode
import Api.Rules exposing (Rules)
import Base64
import Expect
import Json.Decode as D exposing (Decoder)
import Json.Encode as E
import Lobby.Api as Api exposing (Problem(..))
import Lobby.Sessions as Sessions
import Lobby.Turns as Turns
import Test exposing (Test, describe, test)
import Time


{-| From the JSON of neper to the type of astrum.
-}
convert : Decoder E.Value -> Decoder a -> String -> Result String a
convert ours theirs json =
    D.decodeString ours json
        |> Result.andThen (D.decodeValue theirs)
        |> Result.mapError D.errorToString


suite : Test
suite =
    describe "The answers of neper"
        [ test "a session, without the fields that are false, empty or zero" <|
            \_ ->
                """{"id": "ring", "name": "Ring", "private": true, "state": "started", "members": null, "managers": ["merryID"],
                    "players": [{"id": "b", "player_order": 1, "is_bot": true, "bot_race_name": "Robotoids"},
                                {"id": "a", "user_profile_id": "merryID", "ready": true}]}"""
                    |> convert (Sessions.session Time.utc) Astrum.session
                    |> Result.map
                        (\{ isPublic, members, managers, rulesIsSet, pendingInvitation, players } ->
                            { flags = [ isPublic, rulesIsSet, pendingInvitation ]
                            , people = ( members, managers )
                            , players = players
                            }
                        )
                    |> Expect.equal
                        (Ok
                            { flags = [ False, False, False ]
                            , people = ( [], [ "merryID" ] )
                            , players =
                                [ { id = "a", userProfileId = "merryID", ready = True, playerOrder = 0, isBot = False, botRaceName = Nothing }
                                , { id = "b", userProfileId = "", ready = False, playerOrder = 1, isBot = True, botRaceName = Just "Robotoids" }
                                ]
                            }
                        )
        , test "a deadline, with its date in the time of the player" <|
            \_ ->
                [ """{"id": "ring", "name": "Ring", "deadline": {"minutes": 1440, "replace_missing": true, "missed": true, "due_at": "2026-12-30T17:05:00Z"}}"""
                , """{"id": "ring", "name": "Ring", "deadline": {"minutes": 90}}"""
                , """{"id": "ring", "name": "Ring"}"""
                ]
                    |> List.map (convert (Sessions.session (Time.customZone 60 [])) Astrum.session >> Result.map .deadline)
                    |> Expect.equal
                        [ Ok (Just { minutes = 1440, replaceMissing = True, dueAt = "2026-12-30 18:05", missed = True })
                        , Ok (Just { minutes = 90, replaceMissing = False, dueAt = "", missed = False })
                        , Ok Nothing
                        ]
        , test "a session without a name is refused, not shown empty" <|
            \_ -> D.decodeString (Sessions.session Time.utc) """{"id": "ring"}""" |> Expect.err
        , test "rules are the same after neper kept them" <|
            \_ ->
                List.map kept [ rules, { rules | randomSeed = Just 7 }, allChoices ]
                    |> Expect.equal [ Ok rules, Ok { rules | randomSeed = Just 7 }, Ok allChoices ]
        , test "the names of the rules are those of neper" <|
            \_ ->
                Api.Encode.setRules "" "" { rules | randomSeed = Just 7 }
                    |> D.decodeValue (D.field "rules" Sessions.rulesToNeper)
                    |> Result.andThen (D.decodeValue (D.keyValuePairs D.value))
                    |> Result.map (List.map Tuple.first >> List.sort)
                    |> Expect.equal (Ok neperRules)
        , test "victory conditions that neper does not have get the values of astrum" <|
            \_ ->
                D.decodeString Sessions.rulesFromNeper "{}"
                    |> Result.andThen (D.decodeValue (D.map2 Tuple.pair (D.field "vcExceedScoreOfValue" D.int) (D.field "randomSeed" (D.nullable D.int))))
                    |> Expect.equal (Ok ( 11000, Nothing ))
        , test "why a turn is blocked" <|
            \_ ->
                """{"year": 2417, "summary": "blocked", "attempts": [{"orders": "all_orders", "player_order": null, "result": "blocking"},
                    {"orders": "one_player", "player_order": 0, "nickname": "merry", "result": "ok"}]}"""
                    |> convert Turns.failureReport Astrum.turnFailure
                    |> Result.map (.attempts >> List.map (\{ playerOrder, nickname, blocking } -> ( playerOrder, nickname, blocking )))
                    |> Expect.equal (Ok [ ( Nothing, "", True ), ( Just 0, "merry", False ) ])
        , test "the backup has the files that exist, with the number of their player" <|
            \_ ->
                """{"year": 2417, "universe": "dW5pdmVyc2U=", "host_file": "aG9zdA==",
                    "turns": [{"b64_data": "Zmlyc3Q="}, {"b64_data": "c2Vjb25k"}],
                    "orders": [{"b64_data": ""}, {"b64_data": "b3JkZXJz"}]}"""
                    |> D.decodeString Turns.backupFiles
                    |> Result.map (Tuple.mapSecond (List.map (Tuple.mapSecond (Base64.fromBytes >> Maybe.withDefault "?"))))
                    |> Expect.equal
                        (Ok
                            ( 2417
                            , [ ( "game.xy", "dW5pdmVyc2U=" )
                              , ( "game.hst", "aG9zdA==" )
                              , ( "game.m1", "Zmlyc3Q=" )
                              , ( "game.m2", "c2Vjb25k" )
                              , ( "game.x2", "b3JkZXJz" )
                              ]
                            )
                        )
        , test "a backup with a file that cannot be read is refused" <|
            \_ -> D.decodeString Turns.backupFiles """{"year": 2417, "universe": "?"}""" |> Expect.err
        , test "an identifier cannot change the path" <|
            \_ -> Api.at [ "sessions", "../user_profiles?a" ] |> Expect.equal "/sessions/..%2Fuser_profiles%3Fa"
        , test "problems have the texts of astrum" <|
            \_ ->
                List.map Api.problemText [ Status 403 "no", Status 502 "", Other "no saved credentials" ]
                    |> Expect.equal [ "API error 403: no", "HTTP 502", "no saved credentials" ]
        ]


rules : Rules
rules =
    Api.Rules.defaultRules


{-| Every choice is the contrary of the default, and every value another one.
-}
allChoices : Rules
allChoices =
    { rules
        | maximumMinerals = not rules.maximumMinerals
        , slowerTechAdvances = not rules.slowerTechAdvances
        , acceleratedBbsPlay = not rules.acceleratedBbsPlay
        , noRandomEvents = not rules.noRandomEvents
        , computerPlayersFormAlliances = not rules.computerPlayersFormAlliances
        , publicPlayerScores = not rules.publicPlayerScores
        , galaxyClumping = not rules.galaxyClumping
        , vcOwnsPercentOfPlanets = not rules.vcOwnsPercentOfPlanets
        , vcOwnsPercentOfPlanetsValue = 21
        , vcAttainTechInFields = not rules.vcAttainTechInFields
        , vcAttainTechInFieldsTechValue = 9
        , vcAttainTechInFieldsFieldsValue = 3
        , vcExceedScoreOf = not rules.vcExceedScoreOf
        , vcExceedScoreOfValue = 2000
        , vcExceedNextPlayerScoreBy = not rules.vcExceedNextPlayerScoreBy
        , vcExceedNextPlayerScoreByValue = 30
        , vcHasProductionCapacityOf = not rules.vcHasProductionCapacityOf
        , vcHasProductionCapacityOfValue = 40
        , vcOwnsCapitalShips = not rules.vcOwnsCapitalShips
        , vcOwnsCapitalShipsValue = 50
        , vcHaveHighestScoreAfterYears = not rules.vcHaveHighestScoreAfterYears
        , vcHaveHighestScoreAfterYearsValue = 60
        , vcWinnerMustMeet = 5
        , vcMinYearsBeforeWinner = 70
    }


{-| Sent to neper, and received again.
-}
kept : Rules -> Result String Rules
kept asked =
    Api.Encode.setRules "" "" asked
        |> D.decodeValue (D.field "rules" Sessions.rulesToNeper)
        |> Result.mapError D.errorToString
        |> Result.andThen (E.encode 0 >> convert Sessions.rulesFromNeper Astrum.rules)


{-| As in the definition of the API of neper (neper-api.yaml).
-}
neperRules : List String
neperRules =
    [ "accelerated_bbs_play"
    , "computer_players_form_alliances"
    , "density"
    , "galaxy_clumping"
    , "maximum_minerals"
    , "no_random_events"
    , "public_player_scores"
    , "random_seed"
    , "slower_tech_advances"
    , "starting_distance"
    , "universe_size"
    , "vc_at_least_x_years_must_pass_before_a_winner_is_declared"
    , "vc_attain_tech_X_in_Y_field"
    , "vc_attain_tech_X_in_Y_field_fields_value"
    , "vc_attain_tech_X_in_Y_field_tech_value"
    , "vc_exceed_next_player_score_by_x"
    , "vc_exceed_next_player_score_by_x_value"
    , "vc_exceed_score_of_x"
    , "vc_exceed_score_of_x_value"
    , "vc_has_production_capacity_of_x_thousand"
    , "vc_has_production_capacity_of_x_thousand_value"
    , "vc_have_highest_score_after_x_years"
    , "vc_have_highest_score_after_x_years_value"
    , "vc_owns_x_capital_ships"
    , "vc_owns_x_capital_ships_value"
    , "vc_owns_x_percent_of_planets"
    , "vc_owns_x_percent_of_planets_value"
    , "vc_winner_must_meet_x_of_the_above"
    ]
