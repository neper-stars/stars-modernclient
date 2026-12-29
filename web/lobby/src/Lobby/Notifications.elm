module Lobby.Notifications exposing (Change, approves, decoder, forInterface, forPlayer, ports, protocols, retryDelay)

{-| What neper tells by itself, through a WebSocket: what initWailsEvents and app\_auth.go of astrum do.
-}

import Dict exposing (Dict)
import Json.Decode as D exposing (Decoder)
import Json.Encode as E
import Lobby.Api as Api exposing (Access, Done(..), Reply, User)
import Lobby.Json as Json exposing (with)
import Task


{-| meta: details that depend on the kind, an object or null.
-}
type alias Change =
    { kind : String
    , id : String
    , action : String
    , meta : D.Value
    }


decoder : Decoder Change
decoder =
    D.succeed Change
        |> with (D.field "type" D.string)
        |> with (Json.text "id")
        |> with (D.field "action" D.string)
        |> with (D.maybe (D.field "metadata" D.value) |> D.map (Maybe.withDefault E.null))


{-| A page cannot send headers with a WebSocket. It gives its token as a protocol, that neper does not repeat.
-}
protocols : String -> List String
protocols token =
    [ "neper", "neper.bearer." ++ token ]


{-| Seconds to wait before the connection is tried again, after some failures: 5, 10, 20, 40, 60, 60...
-}
retryDelay : Int -> Int
retryDelay failures =
    min 60 (5 * 2 ^ min 4 failures)



-- FOR THE INTERFACE


ports : List String
ports =
    [ sessionTurn, pendingRegistration ] ++ Dict.values simplePorts


sessionTurn : String
sessionTurn =
    "notificationSessionTurn"


pendingRegistration : String
pendingRegistration =
    "notificationPendingRegistration"


simplePorts : Dict String String
simplePorts =
    Dict.fromList
        [ ( "session", "notificationSession" )
        , ( "invitation", "notificationInvitation" )
        , ( "race", "notificationRace" )
        , ( "ruleset", "notificationRuleset" )
        , ( "session_player_race", "notificationPlayerRace" )
        , ( "order_status", "notificationOrderStatus" )
        , ( "turn_failure", "notificationTurnFailure" )
        , ( "file_access", "notificationFileAccess" )
        , ( "player_control", "notificationPlayerControl" )
        ]


{-| The port of the interface and what it gets, for the changes that astrum knows.
-}
forInterface : String -> Change -> Maybe ( String, E.Value )
forInterface server { kind, id, action, meta } =
    let
        isSimple =
            List.member action [ "created", "updated", "deleted" ]

        data more =
            E.object ([ ( "serverUrl", E.string server ), ( "action", E.string action ) ] ++ more)
    in
    case kind of
        "session_turn" ->
            if isSimple || action == "ready" then
                Just ( sessionTurn, data [ ( "sessionId", E.string id ), ( "year", detail "year" meta ) ] )

            else
                Nothing

        "pending_registration" ->
            if List.member action [ "created", "approved", "rejected" ] then
                Just
                    ( pendingRegistration
                    , data
                        [ ( "id", E.string id )
                        , ( "userProfileId", detail "user_profile_id" meta )
                        , ( "nickname", detail "nickname" meta )
                        ]
                    )

            else
                Nothing

        _ ->
            if isSimple then
                Dict.get kind simplePorts |> Maybe.map (\name -> ( name, data [ ( "id", E.string id ) ] ))

            else
                Nothing


detail : String -> D.Value -> E.Value
detail name =
    D.decodeValue (D.field name D.value) >> Result.withDefault E.null



-- FOR THE PLAYER, EVEN WHEN THE PAGE IS NOT VISIBLE


{-| The registration of this player is accepted.
-}
approves : User -> Change -> Bool
approves user { kind, action, meta } =
    kind == "pending_registration" && action == "approved" && isAbout user meta


isAbout : User -> D.Value -> Bool
isAbout user meta =
    D.decodeValue (Json.text "user_profile_id") meta == Ok user.id


{-| What the browser shows on the desktop, with the texts of astrum.
-}
forPlayer : User -> Change -> Maybe (Access -> Reply)
forPlayer user { kind, id, action, meta } =
    let
        text name =
            D.decodeValue (Json.text name) meta |> Result.withDefault ""

        year =
            D.decodeValue (Json.number "year") meta |> Result.withDefault 0 |> String.fromInt

        allYears =
            D.decodeValue (Json.flag "all_years") meta |> Result.withDefault False

        isMine =
            isAbout user meta
    in
    case ( kind, action ) of
        ( "session_turn", "ready" ) ->
            Just (inSession id (\name -> Notify { title = "Turn Ready", body = "Year " ++ year ++ " is ready in " ++ name }))

        ( "turn_failure", "created" ) ->
            Just (inSession id (\name -> Notify { title = "Turn blocked in " ++ name, body = text "summary" }))

        ( "file_access", "created" ) ->
            -- Who did it was warned, and agreed
            if isMine then
                Nothing

            else
                Just <|
                    inSession id <|
                        \name ->
                            Notify
                                { title = "Files accessed in " ++ name
                                , body =
                                    text "nickname"
                                        ++ " downloaded the files of all players"
                                        ++ (if allYears then
                                                ", up to year "

                                            else
                                                " for year "
                                           )
                                        ++ year
                                }

        ( "pending_registration", "approved" ) ->
            if isMine then
                Just <|
                    \_ ->
                        Task.succeed <|
                            Notify
                                { title = "Registration Approved"
                                , body =
                                    if text "nickname" == "" then
                                        "Your registration has been approved"

                                    else
                                        "Your registration as " ++ text "nickname" ++ " has been approved"
                                }

            else
                Nothing

        _ ->
            Nothing


{-| With the name of the session, or its identifier if neper does not give the name.
-}
inSession : String -> (String -> Done) -> Access -> Reply
inSession id notify access =
    Api.get access (Api.at [ "sessions", id ]) (D.field "name" D.string)
        |> Task.onError (\_ -> Task.succeed id)
        |> Task.map notify
