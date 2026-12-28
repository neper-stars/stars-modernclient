module Lobby.Turns exposing (backup, backupFiles, failure, failureReport, fileAccess, fileAccesses, get, history, latest, ordersStatus, unblock)

{-| Turns of a session, blocked turns and backups: what app\_turns.go and app\_game.go of astrum do.
-}

import Base64
import Bytes exposing (Bytes)
import Iso8601
import Json.Decode as D exposing (Decoder)
import Json.Encode as E
import Lobby.Api as Api exposing (Access, Done(..), Problem(..), Reply)
import Lobby.Json as Json exposing (with)
import Task exposing (Task)
import Time
import Zip
import Zip.Entry


get : { sessionId : String, year : Int } -> Access -> Reply
get { sessionId, year } access =
    Api.get access (Api.at [ "sessions", sessionId, "turn", String.fromInt year ]) (turn sessionId)
        |> Task.map Answer


latest : String -> Access -> Reply
latest sessionId access =
    Api.get access (latestPath sessionId) (turn sessionId) |> Task.map Answer


latestPath : String -> String
latestPath sessionId =
    Api.at [ "sessions", sessionId, "turn", "latest" ]


turn : String -> Decoder E.Value
turn sessionId =
    let
        file name =
            D.oneOf [ D.at [ "turn", name ] D.string, D.succeed "" ]
    in
    D.map3
        (\year universe content ->
            E.object
                [ ( "sessionId", E.string sessionId )
                , ( "year", E.int year )
                , ( "universe", E.string universe )
                , ( "turn", E.string content )
                ]
        )
        (D.field "year" D.int)
        (file "universe")
        (file "turn")


latestYear : String -> Access -> Task Problem Int
latestYear sessionId access =
    Api.get access (latestPath sessionId) (D.field "year" D.int)


{-| Who sent their orders for the latest turn.
-}
ordersStatus : String -> Access -> Reply
ordersStatus sessionId access =
    let
        player =
            D.map4
                (\order nickname isBot submitted ->
                    E.object
                        [ ( "playerOrder", E.int order )
                        , ( "nickname", E.string nickname )
                        , ( "isBot", E.bool isBot )
                        , ( "submitted", E.bool submitted )
                        ]
                )
                (Json.number "player_order")
                (Json.text "nickname")
                (Json.flag "is_bot")
                (Json.flag "submitted")

        answer year players =
            E.object
                [ ( "sessionId", E.string sessionId )
                , ( "pendingYear", E.int year )
                , ( "players", E.list identity (Maybe.withDefault [] players) )
                ]
    in
    latestYear sessionId access
        |> Task.andThen
            (\year ->
                Api.get access (Api.at [ "sessions", sessionId, "orders", String.fromInt year ]) (D.nullable (D.list player))
                    |> Task.map (answer year >> Answer)
            )



-- BLOCKED TURNS


{-| Why the current turn could not be generated, or null.
-}
failure : String -> Access -> Reply
failure sessionId access =
    latestYear sessionId access
        |> Task.map String.fromInt
        -- There is no turn yet: its creation can be blocked too
        |> Task.onError (\_ -> Task.succeed "latest")
        |> Task.andThen (\year -> Api.get access (Api.at [ "sessions", sessionId, "turn", year, "failure" ]) failureReport)
        |> Task.onError
            (\problem ->
                case problem of
                    Status 404 _ ->
                        Task.succeed E.null

                    _ ->
                        Task.fail problem
            )
        |> Task.map Answer


failureReport : Decoder E.Value
failureReport =
    let
        attempt =
            D.succeed
                (\orders player nickname result engine error screenshot ->
                    E.object
                        [ ( "orders", E.string orders )
                        , ( "playerOrder", player |> Maybe.map E.int |> Maybe.withDefault E.null )
                        , ( "nickname", E.string nickname )
                        , ( "blocking", E.bool (result == "blocking") )
                        , ( "engineMessage", E.string engine )
                        , ( "error", E.string error )
                        , ( "screenshot", E.string screenshot )
                        ]
                )
                |> with (Json.text "orders")
                |> with (Json.maybe "player_order" D.int)
                |> with (Json.text "nickname")
                |> with (Json.text "result")
                |> with (Json.text "engine_message")
                |> with (Json.text "error")
                |> with (Json.text "screenshot")
    in
    D.map3
        (\year summary attempts ->
            E.object
                [ ( "year", E.int year )
                , ( "summary", E.string summary )
                , ( "attempts", E.list identity attempts )
                ]
        )
        (D.field "year" D.int)
        (Json.text "summary")
        (Json.list "attempts" attempt)


{-| Discard the orders of some players, or try again with the same ones.
-}
unblock : { sessionId : String, year : Int, discarded : List Int } -> Access -> Reply
unblock { sessionId, year, discarded } access =
    Api.post access
        (Api.at [ "sessions", sessionId, "turn", String.fromInt year, "unblock" ])
        (Just (E.object [ ( "discard_orders", E.list E.int discarded ) ]))
        (D.succeed ())
        |> Task.map (\() -> Answer E.null)



-- FILES OF ALL PLAYERS


{-| Who downloaded the files of all players.
-}
fileAccesses : String -> Access -> Reply
fileAccesses sessionId access =
    Time.here
        |> Task.andThen
            (\zone ->
                Api.get access (Api.at [ "sessions", sessionId, "file_accesses" ]) (D.nullable (D.list (fileAccess zone)))
            )
        |> Task.map (Maybe.withDefault [] >> E.list identity >> Answer)


fileAccess : Time.Zone -> Decoder E.Value
fileAccess zone =
    D.map4
        (\nickname year allYears date ->
            E.object
                [ ( "nickname", E.string nickname )
                , ( "year", E.int year )
                , ( "allYears", E.bool allYears )
                , ( "date", E.string (localTime zone date) )
                ]
        )
        (Json.text "nickname")
        (Json.number "year")
        (Json.flag "all_years")
        (D.field "created_at" Iso8601.decoder)


localTime : Time.Zone -> Time.Posix -> String
localTime zone date =
    let
        two number =
            String.padLeft 2 '0' (String.fromInt number)
    in
    String.fromInt (Time.toYear zone date)
        ++ "-"
        ++ two (monthNumber (Time.toMonth zone date))
        ++ "-"
        ++ two (Time.toDay zone date)
        ++ " "
        ++ two (Time.toHour zone date)
        ++ ":"
        ++ two (Time.toMinute zone date)


monthNumber : Time.Month -> Int
monthNumber month =
    case month of
        Time.Jan ->
            1

        Time.Feb ->
            2

        Time.Mar ->
            3

        Time.Apr ->
            4

        Time.May ->
            5

        Time.Jun ->
            6

        Time.Jul ->
            7

        Time.Aug ->
            8

        Time.Sep ->
            9

        Time.Oct ->
            10

        Time.Nov ->
            11

        Time.Dec ->
            12


{-| The files of all players for the current year. The server tells the players.
-}
backup : String -> Access -> Reply
backup sessionId access =
    Task.map2
        (\date ( year, files ) ->
            let
                entry ( name, content ) =
                    Zip.Entry.compress
                        { path = "backup/" ++ String.fromInt year ++ "/" ++ name
                        , lastModified = ( Time.utc, date )
                        , comment = Nothing
                        }
                        content
            in
            Save (String.fromInt year ++ "-backup.zip") (Zip.toBytes (Zip.fromEntries (List.map entry files)))
        )
        Time.now
        (Api.get access (Api.at [ "sessions", sessionId, "files" ]) backupFiles)


{-| The year, then the name and the content of each file that exists.
-}
backupFiles : Decoder ( Int, List ( String, Bytes ) )
backupFiles =
    let
        ofPlayers letter name =
            Json.list name (Json.text "b64_data")
                |> D.map (List.indexedMap (\index data -> ( "game." ++ letter ++ String.fromInt (index + 1), data )))

        content ( name, data ) =
            case ( String.isEmpty data, Base64.toBytes data ) of
                ( True, _ ) ->
                    D.succeed Nothing

                ( False, Just found ) ->
                    D.succeed (Just ( name, found ))

                ( False, Nothing ) ->
                    D.fail ("failed to decode " ++ name)

        all universe host turns orders =
            ( "game.xy", universe ) :: ( "game.hst", host ) :: turns ++ orders
    in
    D.map2 Tuple.pair
        (D.field "year" D.int)
        (D.map4 all (Json.text "universe") (Json.text "host_file") (ofPlayers "m" "turns") (ofPlayers "x" "orders")
            |> D.andThen (List.foldr (content >> D.map2 (::)) (D.succeed []))
            |> D.map (List.filterMap identity)
        )


{-| The files of all the years: those of the player, or of everyone when the session is archived.
-}
history : String -> Access -> Reply
history sessionId access =
    Api.bytes access (Api.at [ "sessions", sessionId, "backup" ]) |> Task.map (Save "historic-backup.zip")
