module TableTest exposing (suite)

import Api.Encode as Astrum
import Api.Rules
import AstrumPorts
import Dict
import Expect
import Json.Decode as D
import Json.Encode as E
import Lobby.Notifications as Notifications
import Lobby.Table as Table exposing (Action(..))
import Set exposing (Set)
import Test exposing (Test, describe, test)


server : String
server =
    "https://neper.test"


{-| The ports that only this page has.
-}
ours : Set String
ours =
    Set.fromList [ "getToken", "tokenReceived" ]


questions : List String
questions =
    Dict.keys Table.answered


answers : Set String
answers =
    Dict.values Table.answered |> List.filterMap .answer |> Set.fromList


events : List String
events =
    [ Table.events.sessionsUpdated, Table.events.connectionChanged, Table.events.escapePressed ] ++ Notifications.ports


suite : Test
suite =
    describe "The ports of astrum"
        [ test "are all in the table, once" <|
            \_ ->
                (questions ++ Set.toList answers ++ events ++ List.concatMap Tuple.second Table.hidden)
                    |> List.filter (\name -> not (Set.member name ours))
                    |> List.sort
                    |> Expect.equalLists (List.sort (AstrumPorts.asked ++ AstrumPorts.received))
        , test "go the right way" <|
            \_ ->
                let
                    wrong names known =
                        Set.diff (Set.diff (Set.fromList names) ours) (Set.fromList known) |> Set.toList
                in
                ( wrong questions AstrumPorts.asked, wrong (Set.toList answers ++ events) AstrumPorts.received )
                    |> Expect.equal ( [], [] )
        , describe "are understood as astrum sends them" (List.map understood sent)
        , test "an answer repeats the server, even when the question is only its address" <|
            \_ ->
                [ repeated "getSessions" (E.string server)
                , repeated "quitSession" (Astrum.getSession server "ring")
                , repeated "getRules" (Astrum.getRules server "ring")
                , repeated "getServers" E.null
                ]
                    |> Expect.equal
                        [ """{"serverUrl":"https://neper.test"}"""
                        , """{"serverUrl":"https://neper.test"}"""
                        , """{"serverUrl":"https://neper.test","sessionId":"ring"}"""
                        , "{}"
                        ]
        ]


repeated : String -> E.Value -> String
repeated name question =
    Dict.get name Table.answered
        |> Maybe.map (\{ repeats } -> E.encode 0 (E.object (Table.repeated repeats question)))
        |> Maybe.withDefault ("no port " ++ name)


sent : List ( String, E.Value )
sent =
    [ ( "connect", Astrum.connect server "merry" "key" )
    , ( "register", Astrum.register server "merry" "merry@shire.test" "" )
    , ( "createUser", Astrum.createUser server "merry" "merry@shire.test" )
    , ( "deleteUser", Astrum.deleteUser server "merryID" )
    , ( "approveRegistration", Astrum.approveRegistration server "merryID" )
    , ( "rejectRegistration", Astrum.rejectRegistration server "merryID" )
    , ( "createSession", Astrum.createSession server "Ring" True )
    , ( "joinSession", Astrum.joinSession server "ring" )
    , ( "getSession", Astrum.getSession server "ring" )
    , ( "acceptInvitation", Astrum.acceptInvitation server "one" )
    , ( "declineInvitation", Astrum.declineInvitation server "one" )
    , ( "cancelSentInvitation", Astrum.cancelSentInvitation server "one" )
    , ( "getRules", Astrum.getRules server "ring" )
    , ( "setRules", Astrum.setRules server "ring" Api.Rules.defaultRules )
    , ( "getSessionPlayerRace", Astrum.getSessionPlayerRace server "ring" )
    , ( "getRaceTemplate", Astrum.getRaceTemplate server "humanoid" )
    , ( "loadRaceFileConfig", Astrum.loadRaceFileConfig server "hobbits" )
    , ( "getTurn", Astrum.getTurn server "ring" 2417 True )
    , ( "getLatestTurn", Astrum.getLatestTurn server "ring" )
    , ( "getOrdersStatus", Astrum.getOrdersStatus server "ring" )
    , ( "getTurnFailure", Astrum.getTurnFailure server "ring" )
    , ( "setDeadline", Astrum.setDeadline server "ring" { minutes = 1440, replaceMissing = True } )
    , ( "unblockTurn", Astrum.unblockTurn server "ring" 2417 [ 0, 3 ] )
    , ( "getFileAccesses", Astrum.getFileAccesses server "ring" )
    ]


understood : ( String, E.Value ) -> Test
understood ( name, question ) =
    test name <|
        \_ ->
            let
                check decoder =
                    case D.decodeValue decoder question of
                        Ok _ ->
                            Expect.pass

                        Err error ->
                            Expect.fail (D.errorToString error)
            in
            case Dict.get name Table.answered |> Maybe.map .action of
                Just (Ask decoder) ->
                    check decoder

                Just (Connect decoder) ->
                    check decoder

                Just (Register decoder) ->
                    check decoder

                _ ->
                    Expect.fail "another action was expected"
