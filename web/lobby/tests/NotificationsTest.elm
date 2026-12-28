module NotificationsTest exposing (suite)

import Expect
import Json.Decode as D
import Json.Encode as E
import Lobby.Notifications as Notifications
import Test exposing (Test, describe, test)


suite : Test
suite =
    describe "The notifications of neper"
        [ test "reach the port of astrum, with what it expects" <|
            \_ ->
                List.map interface
                    [ """{"type": "session", "id": "ring", "action": "updated", "timestamp": 1}"""
                    , """{"type": "session_turn", "id": "ring", "action": "ready", "timestamp": 1, "metadata": {"year": 2401}}"""
                    , """{"type": "session_turn", "id": "ring", "action": "deleted", "timestamp": 1}"""
                    , """{"type": "pending_registration", "id": "samID", "action": "approved", "metadata": {"user_profile_id": "samID", "nickname": "sam"}}"""
                    ]
                    |> Expect.equal
                        [ Just ( "notificationSession", """{"serverUrl":"S","action":"updated","id":"ring"}""" )
                        , Just ( "notificationSessionTurn", """{"serverUrl":"S","action":"ready","sessionId":"ring","year":2401}""" )
                        , Just ( "notificationSessionTurn", """{"serverUrl":"S","action":"deleted","sessionId":"ring","year":null}""" )
                        , Just ( "notificationPendingRegistration", """{"serverUrl":"S","action":"approved","id":"samID","userProfileId":"samID","nickname":"sam"}""" )
                        ]
        , test "that astrum does not know are ignored" <|
            \_ ->
                List.map interface
                    [ """{"type": "session", "id": "ring", "action": "member_left"}"""
                    , """{"type": "player_control", "id": "ring", "action": "updated"}"""
                    , """{"type": "weather", "id": "ring", "action": "created"}"""
                    , "no JSON"
                    ]
                    |> Expect.equal [ Nothing, Nothing, Nothing, Nothing ]
        , test "are shown on the desktop when they matter to this player" <|
            \_ ->
                List.map isShown
                    [ """{"type": "session_turn", "id": "ring", "action": "ready", "metadata": {"year": 2401}}"""
                    , """{"type": "session_turn", "id": "ring", "action": "created", "metadata": {"year": 2401}}"""
                    , """{"type": "file_access", "id": "ring", "action": "created", "metadata": {"user_profile_id": "pippinID"}}"""
                    , """{"type": "file_access", "id": "ring", "action": "created", "metadata": {"user_profile_id": "merryID"}}"""
                    , """{"type": "pending_registration", "id": "merryID", "action": "approved", "metadata": {"user_profile_id": "merryID"}}"""
                    , """{"type": "pending_registration", "id": "samID", "action": "approved", "metadata": {"user_profile_id": "samID"}}"""
                    ]
                    |> Expect.equal [ True, False, True, False, True, False ]
        , test "are asked again later and later, but at least each minute" <|
            \_ -> List.map Notifications.retryDelay [ 0, 1, 2, 3, 4, 100 ] |> Expect.equal [ 5, 10, 20, 40, 60, 60 ]
        ]


interface : String -> Maybe ( String, String )
interface message =
    D.decodeString Notifications.decoder message
        |> Result.toMaybe
        |> Maybe.andThen (Notifications.forInterface "S")
        |> Maybe.map (Tuple.mapSecond (E.encode 0))


isShown : String -> Bool
isShown message =
    D.decodeString Notifications.decoder message
        |> Result.toMaybe
        |> Maybe.andThen (Notifications.forPlayer { id = "merryID", nickname = "merry" })
        |> Maybe.map (\_ -> True)
        |> Maybe.withDefault False
