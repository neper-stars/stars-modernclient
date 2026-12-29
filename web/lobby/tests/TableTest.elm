module TableTest exposing (suite)

import Api.Encode as Astrum
import Api.Rules
import Dict
import Expect
import Json.Decode as D
import Json.Encode as E
import Lobby.Table as Table exposing (Action(..))
import Test exposing (Test, describe, test)


server : String
server =
    "https://neper.test"


suite : Test
suite =
    describe "The ports of astrum"
        [ test "that nobody answers are told" <|
            \_ ->
                Table.differences { asked = [ "getServers", "openGameDir", "makeTea" ], received = [ "serversReceived", "teaReady" ] }
                    |> List.filter (not << String.startsWith "astrum never asks")
                    |> List.filter (not << String.startsWith "astrum does not listen")
                    |> Expect.equal [ "astrum asks, without an answer here: makeTea", "astrum expects, but never gets: teaReady" ]
        , test "that are gone, or go the other way, are told" <|
            \_ ->
                Table.differences { asked = [ "serversReceived" ], received = [ "getServers" ] }
                    |> Expect.all
                        [ List.member "astrum never asks: getServers" >> Expect.equal True
                        , List.member "astrum does not listen to: serversReceived" >> Expect.equal True
                        , List.member "astrum asks, without an answer here: serversReceived" >> Expect.equal True
                        ]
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
