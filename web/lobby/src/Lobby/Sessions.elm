module Lobby.Sessions exposing
    ( accept
    , addBot
    , archive
    , control
    , create
    , decline
    , delete
    , get
    , invitations
    , invite
    , join
    , list
    , listWithArchived
    , promote
    , quit
    , removeBot
    , reorder
    , rules
    , rulesFromNeper
    , rulesToNeper
    , sentInvitations
    , session
    , setDeadline
    , setRules
    , start
    , switchToAI
    , switchToHuman
    )

{-| Sessions, invitations, rules and players: what app\_sessions.go, app\_game.go and app\_users.go of astrum do.
-}

import Iso8601
import Json.Decode as D exposing (Decoder)
import Json.Encode as E
import Lobby.Api as Api exposing (Access, Done(..), Reply)
import Lobby.Date as Date
import Lobby.Json as Json exposing (with)
import Task exposing (Task)
import Time


{-| Dates are shown in the time of the player.
-}
here : (Time.Zone -> Task x a) -> Task x a
here ask =
    Time.here |> Task.andThen ask


list : Access -> Reply
list access =
    here (session >> listOf >> Api.get access "/sessions") |> Task.map Answer


listWithArchived : Access -> Reply
listWithArchived access =
    here (session >> listOf >> Api.get access "/sessions?include_archived=true") |> Task.map Answer


get : String -> Access -> Reply
get id access =
    here (session >> Api.get access (Api.at [ "sessions", id ])) |> Task.map Answer


create : { name : String, isPublic : Bool } -> Access -> Reply
create { name, isPublic } access =
    let
        body =
            E.object [ ( "name", E.string name ), ( "private", E.bool (not isPublic) ) ]
    in
    here (session >> Api.post access "/sessions" (Just body)) |> Task.map Answer


join : String -> Access -> Reply
join id access =
    here (session >> Api.post access (Api.at [ "sessions", id, "join" ]) Nothing) |> Task.map Answer


quit : String -> Access -> Reply
quit id =
    act [ "sessions", id, "quit" ] Nothing


archive : String -> Access -> Reply
archive id =
    act [ "sessions", id, "archive" ] Nothing


delete : String -> Access -> Reply
delete id =
    remove [ "sessions", id ]


promote : { sessionId : String, memberId : String } -> Access -> Reply
promote { sessionId, memberId } =
    act [ "sessions", sessionId, "promote", memberId ] Nothing


{-| Limit the time that players have for each turn, or no longer do with 0 minutes.
-}
setDeadline : { sessionId : String, minutes : Int, replaceMissing : Bool } -> Access -> Reply
setDeadline { sessionId, minutes, replaceMissing } access =
    if minutes == 0 then
        remove [ "sessions", sessionId, "deadline" ] access

    else
        Api.put access
            (Api.at [ "sessions", sessionId, "deadline" ])
            (Just (E.object [ ( "minutes", E.int minutes ), ( "replace_missing", E.bool replaceMissing ) ]))
            (D.succeed ())
            |> Task.map (\() -> Answer E.null)


{-| Start the game: the server creates the universe and the first turn.
-}
start : String -> Access -> Reply
start id =
    act [ "sessions", id, "game" ] Nothing


act : List String -> Maybe E.Value -> Access -> Reply
act path body access =
    Api.post access (Api.at path) body (D.succeed ()) |> Task.map (\() -> Answer E.null)


remove : List String -> Access -> Reply
remove path access =
    Api.delete access (Api.at path) |> Task.map (\() -> Answer E.null)


{-| The server gives null for an empty list.
-}
listOf : Decoder E.Value -> Decoder E.Value
listOf decoder =
    D.nullable (D.list decoder) |> D.map (Maybe.withDefault [] >> E.list identity)


session : Time.Zone -> Decoder E.Value
session zone =
    D.succeed
        (\id name private members managers state rulesIsSet players pending limit ->
            E.object
                [ ( "id", E.string id )
                , ( "name", E.string name )
                , ( "isPublic", E.bool (not private) )
                , ( "members", E.list E.string members )
                , ( "managers", E.list E.string managers )
                , ( "state", E.string state )
                , ( "rulesIsSet", E.bool rulesIsSet )
                , ( "players", players |> List.sortBy Tuple.first |> E.list Tuple.second )
                , ( "pending_invitation", E.bool pending )
                , ( "deadline", limit |> Maybe.withDefault E.null )
                ]
        )
        |> with (D.field "id" D.string)
        |> with (D.field "name" D.string)
        |> with (Json.flag "private")
        |> with (Json.list "members" D.string)
        |> with (Json.list "managers" D.string)
        |> with (Json.text "state")
        |> with (Json.flag "rules_is_set")
        |> with (Json.list "players" player)
        |> with (Json.flag "pending_invitation")
        |> with (Json.maybe "deadline" (deadline zone))


{-| The time that players have for each turn.
-}
deadline : Time.Zone -> Decoder E.Value
deadline zone =
    D.map4
        (\minutes replaceMissing dueAt missed ->
            E.object
                [ ( "minutes", E.int minutes )
                , ( "replaceMissing", E.bool replaceMissing )
                , ( "dueAt", E.string (dueAt |> Maybe.map (Date.local zone) |> Maybe.withDefault "") )
                , ( "missed", E.bool missed )
                ]
        )
        (D.field "minutes" D.int)
        (Json.flag "replace_missing")
        (Json.maybe "due_at" Iso8601.decoder)
        (Json.flag "missed")


{-| A player, with their place in the game.
-}
player : Decoder ( Int, E.Value )
player =
    D.succeed
        (\id user ready order isBot race ->
            ( order
            , E.object
                [ ( "id", E.string id )
                , ( "userProfileId", E.string user )
                , ( "ready", E.bool ready )
                , ( "playerOrder", E.int order )
                , ( "isBot", E.bool isBot )
                , ( "botRaceName", orNull E.string race )
                ]
            )
        )
        |> with (Json.text "id")
        |> with (Json.text "user_profile_id")
        |> with (Json.flag "ready")
        |> with (Json.number "player_order")
        |> with (Json.flag "is_bot")
        |> with (Json.maybe "bot_race_name" D.string)


orNull : (a -> E.Value) -> Maybe a -> E.Value
orNull encode =
    Maybe.map encode >> Maybe.withDefault E.null



-- INVITATIONS


invitations : Access -> Reply
invitations access =
    Api.get access "/invitations" (listOf invitation) |> Task.map Answer


sentInvitations : Access -> Reply
sentInvitations access =
    Api.get access "/invitations/sent" (listOf invitation) |> Task.map Answer


invite : { sessionId : String, userProfileId : String } -> Access -> Reply
invite { sessionId, userProfileId } access =
    let
        body =
            E.object [ ( "session_id", E.string sessionId ), ( "user_profile_id", E.string userProfileId ) ]
    in
    Api.post access (Api.at [ "sessions", sessionId, "invite" ]) (Just body) invitation |> Task.map Answer


accept : String -> Access -> Reply
accept id access =
    here (session >> Api.put access (Api.at [ "invitations", id ]) Nothing) |> Task.map Answer


decline : String -> Access -> Reply
decline id =
    remove [ "invitations", id ]


invitation : Decoder E.Value
invitation =
    [ ( "id", "id" )
    , ( "sessionId", "session_id" )
    , ( "sessionName", "session_name" )
    , ( "userProfileId", "user_profile_id" )
    , ( "inviterId", "inviter_id" )
    , ( "inviterNickname", "inviter_nickname" )
    , ( "inviteeNickname", "invitee_nickname" )
    ]
        |> List.map (\( ours, theirs ) -> Json.text theirs |> D.map (E.string >> Tuple.pair ours))
        |> combine
        |> D.map E.object


combine : List (Decoder a) -> Decoder (List a)
combine =
    List.foldr (D.map2 (::)) (D.succeed [])



-- RULES


rules : String -> Access -> Reply
rules id access =
    Api.get access (Api.at [ "sessions", id, "rules" ]) rulesFromNeper |> Task.map Answer


{-| The rules are already as neper wants them: see rulesToNeper.
-}
setRules : { sessionId : String, rules : E.Value } -> Access -> Reply
setRules asked access =
    Api.post access (Api.at [ "sessions", asked.sessionId, "rules" ]) (Just asked.rules) rulesFromNeper
        |> Task.map Answer


rulesFromNeper : Decoder E.Value
rulesFromNeper =
    let
        numberOf ( ours, theirs, missing ) =
            Json.number theirs
                |> D.map
                    (\value ->
                        ( ours
                        , E.int
                            (if value == 0 then
                                missing

                             else
                                value
                            )
                        )
                    )

        choiceOf ( ours, theirs ) =
            Json.flag theirs |> D.map (E.bool >> Tuple.pair ours)

        seed =
            Json.number "random_seed"
                |> D.map
                    (\value ->
                        ( "randomSeed"
                        , if value == 0 then
                            E.null

                          else
                            E.int value
                        )
                    )
    in
    combine (seed :: List.map numberOf ruleNumbers ++ List.map choiceOf ruleChoices) |> D.map E.object


rulesToNeper : Decoder E.Value
rulesToNeper =
    let
        numberOf ( ours, theirs, _ ) =
            D.field ours D.int |> D.map (E.int >> Just >> Tuple.pair theirs)

        choiceOf ( ours, theirs ) =
            D.field ours D.bool |> D.map (E.bool >> Just >> Tuple.pair theirs)

        seed =
            Json.maybe "randomSeed" D.int |> D.map (Maybe.map E.int >> Tuple.pair "random_seed")
    in
    combine (seed :: List.map numberOf ruleNumbers ++ List.map choiceOf ruleChoices) |> D.map Json.sent


{-| Name in astrum, name in neper, value when the server has none.
-}
ruleNumbers : List ( String, String, Int )
ruleNumbers =
    [ ( "universeSize", "universe_size", 0 )
    , ( "density", "density", 0 )
    , ( "startingDistance", "starting_distance", 0 )
    , ( "vcOwnsPercentOfPlanetsValue", "vc_owns_x_percent_of_planets_value", 60 )
    , ( "vcAttainTechInFieldsTechValue", "vc_attain_tech_X_in_Y_field_tech_value", 22 )
    , ( "vcAttainTechInFieldsFieldsValue", "vc_attain_tech_X_in_Y_field_fields_value", 4 )
    , ( "vcExceedScoreOfValue", "vc_exceed_score_of_x_value", 11000 )
    , ( "vcExceedNextPlayerScoreByValue", "vc_exceed_next_player_score_by_x_value", 100 )
    , ( "vcHasProductionCapacityOfValue", "vc_has_production_capacity_of_x_thousand_value", 100 )
    , ( "vcOwnsCapitalShipsValue", "vc_owns_x_capital_ships_value", 100 )
    , ( "vcHaveHighestScoreAfterYearsValue", "vc_have_highest_score_after_x_years_value", 100 )
    , ( "vcWinnerMustMeet", "vc_winner_must_meet_x_of_the_above", 0 )
    , ( "vcMinYearsBeforeWinner", "vc_at_least_x_years_must_pass_before_a_winner_is_declared", 0 )
    ]


{-| Name in astrum, name in neper.
-}
ruleChoices : List ( String, String )
ruleChoices =
    [ ( "maximumMinerals", "maximum_minerals" )
    , ( "slowerTechAdvances", "slower_tech_advances" )
    , ( "acceleratedBbsPlay", "accelerated_bbs_play" )
    , ( "noRandomEvents", "no_random_events" )
    , ( "computerPlayersFormAlliances", "computer_players_form_alliances" )
    , ( "publicPlayerScores", "public_player_scores" )
    , ( "galaxyClumping", "galaxy_clumping" )
    , ( "vcOwnsPercentOfPlanets", "vc_owns_x_percent_of_planets" )
    , ( "vcAttainTechInFields", "vc_attain_tech_X_in_Y_field" )
    , ( "vcExceedScoreOf", "vc_exceed_score_of_x" )
    , ( "vcExceedNextPlayerScoreBy", "vc_exceed_next_player_score_by_x" )
    , ( "vcHasProductionCapacityOf", "vc_has_production_capacity_of_x_thousand" )
    , ( "vcOwnsCapitalShips", "vc_owns_x_capital_ships" )
    , ( "vcHaveHighestScoreAfterYears", "vc_have_highest_score_after_x_years" )
    ]



-- PLAYERS


reorder : { sessionId : String, players : List ( String, Int ) } -> Access -> Reply
reorder { sessionId, players } access =
    let
        place ( user, order ) =
            E.object [ ( "user_profile_id", E.string user ), ( "player_order", E.int order ) ]
    in
    Api.put access (Api.at [ "sessions", sessionId, "reorder_players" ]) (Just (E.list place players)) (D.succeed ())
        |> Task.map (\() -> Answer E.null)


addBot : { sessionId : String, raceId : String, level : Int } -> Access -> Reply
addBot { sessionId, raceId, level } =
    act [ "sessions", sessionId, "player_race" ]
        (Just (E.object [ ( "race_id", E.string raceId ), ( "is_bot", E.bool True ), ( "bot_level", E.int level ) ]))


removeBot : { sessionId : String, playerRaceId : String } -> Access -> Reply
removeBot { sessionId, playerRaceId } =
    remove [ "sessions", sessionId, "player_race", playerRaceId ]


control : String -> Access -> Reply
control id access =
    Api.get access (Api.at [ "sessions", id, "player_control" ]) (Json.list "players" playerControl)
        |> Task.map (E.list identity >> Answer)


playerControl : Decoder E.Value
playerControl =
    D.succeed
        (\order user nickname isBot aiType status ->
            E.object
                [ ( "playerOrder", E.int order )
                , ( "userProfileId", E.string user )
                , ( "nickname", E.string nickname )
                , ( "isBot", E.bool isBot )
                , ( "aiControlType", orNull E.string aiType )
                , ( "controlStatus", E.string status )
                ]
        )
        |> with (Json.number "player_order")
        |> with (Json.text "user_profile_id")
        |> with (Json.text "nickname")
        |> with (Json.flag "is_bot")
        |> with (Json.maybe "ai_control_type" D.string)
        |> with (Json.text "control_status")


switchToAI : { sessionId : String, playerOrder : Int, aiType : String } -> Access -> Reply
switchToAI { sessionId, playerOrder, aiType } =
    act [ "sessions", sessionId, "player", String.fromInt playerOrder, "switch_to_ai" ]
        (Just (E.object [ ( "ai_type", E.string aiType ) ]))


switchToHuman : { sessionId : String, playerOrder : Int } -> Access -> Reply
switchToHuman { sessionId, playerOrder } =
    act [ "sessions", sessionId, "player", String.fromInt playerOrder, "switch_to_human" ] Nothing
