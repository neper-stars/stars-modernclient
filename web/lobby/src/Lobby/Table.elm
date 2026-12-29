module Lobby.Table exposing (Action(..), Port, Ports, answered, differences, events, repeated)

{-| The ports of astrum (frontend/src/Ports.elm), and what each one does in a browser.

It takes the place of frontend/static/js/ports.js, that calls the Go code of astrum: the same questions get the
same answers. The page tells when astrum has a port that is not here (`differences`), and a browser test looks at it.

-}

import Dict exposing (Dict)
import Json.Decode as D exposing (Decoder)
import Json.Encode as E
import Lobby.Account as Account
import Lobby.Api exposing (Access, Done(..), Reply)
import Lobby.Json as Json
import Lobby.Notifications as Notifications
import Lobby.Races as Races
import Lobby.Sessions as Sessions
import Lobby.Turns as Turns
import Set
import Task


{-| answer: port of the answer, if there is one.
problem: what the text of a problem begins with.
-}
type alias Port =
    { answer : Maybe String
    , repeats : Repeats
    , problem : String
    , action : Action
    }


{-| What an answer repeats of the question, so that the interface finds its place.
-}
type Repeats
    = Nothing_
    | Server
    | Session
    | Id


type Action
    = Servers
    | Connect (Decoder { nickname : String, apikey : String })
    | ConnectRegistered
    | Disconnect
    | Register (Decoder { nickname : String, email : String, message : String })
    | ShowKey
    | Settings
    | Zoom
    | Browser String -- something that only JavaScript can do, with the value of the question
    | OpenPlay (Decoder String)
    | Ask (Decoder (Access -> Reply)) -- for a player who signed in
    | ChooseFile (List String) (Decoder (String -> Access -> Reply)) -- the same, with a file in base 64


answered : Dict String Port
answered =
    Dict.fromList
        [ ( "getServers", answer "serversReceived" Nothing_ "" Servers )

        -- Account
        , ( "connect", answer "connectResult" Server "connection failed: " (Connect credentials) )
        , ( "autoConnect", answer "connectResult" Server "connection failed: " ConnectRegistered )
        , ( "disconnect", answer "disconnectResult" Server "" Disconnect )
        , ( "register", answer "registerResult" Server "registration failed: " (Register registration) )
        , ( "getApiKey", answer "apiKeyReceived" Server "" ShowKey )
        , ( "changeMyApikey", answer "changeApikeyResult" Nothing_ "failed to reset API key: " (ask Account.changeApikey) )

        -- Users
        , ( "getUserProfiles", answer "userProfilesReceived" Server "failed to get user profiles: " (ask Account.profiles) )
        , ( "createUser", answer "createUserResult" Server "failed to create user: " (Ask (D.map2 (\nickname email -> Account.createUser { nickname = nickname, email = email }) (text "nickname") (text "email"))) )
        , ( "deleteUser", answer "deleteUserResult" Server "failed to delete user: " (Ask (D.map Account.deleteUser (text "userId"))) )
        , ( "resetUserApikey", answer "resetApikeyResult" Nothing_ "failed to reset API key: " (Ask (D.map Account.resetApikey (text "userId"))) )
        , ( "getPendingRegistrations", answer "pendingRegistrationsReceived" Server "failed to get pending registrations: " (ask Account.pendingRegistrations) )
        , ( "approveRegistration", answer "approveRegistrationResult" Server "failed to approve registration: " (Ask (D.map Account.approve (text "userId"))) )
        , ( "rejectRegistration", answer "rejectRegistrationResult" Server "failed to reject registration: " (Ask (D.map Account.reject (text "userId"))) )

        -- Sessions
        , ( "getSessions", answer "sessionsReceived" Server "failed to get sessions: " (ask Sessions.list) )
        , ( "getSessionsIncludeArchived", answer "archivedSessionsReceived" Server "failed to get sessions: " (ask Sessions.listWithArchived) )
        , ( "getSession", answer "sessionReceived" Server "failed to get session: " (inSession Sessions.get) )
        , ( "createSession", answer "sessionCreated" Server "failed to create session: " (Ask (D.map2 (\name isPublic -> Sessions.create { name = name, isPublic = isPublic }) (text "name") (D.field "isPublic" D.bool))) )
        , ( "joinSession", answer "sessionJoined" Server "failed to join session: " (inSession Sessions.join) )
        , ( "quitSession", answer "sessionQuit" Server "failed to quit session: " (inSession Sessions.quit) )
        , ( "archiveSession", answer "sessionArchived" Server "failed to archive session: " (inSession Sessions.archive) )
        , ( "deleteSession", answer "sessionDeleted" Server "failed to delete session: " (inSession Sessions.delete) )
        , ( "promoteMember", answer "memberPromoted" Server "failed to promote member: " (Ask (D.map2 (\id member -> Sessions.promote { sessionId = id, memberId = member }) sessionId (text "memberId"))) )

        -- Invitations
        , ( "getInvitations", answer "invitationsReceived" Server "failed to get invitations: " (ask Sessions.invitations) )
        , ( "getSentInvitations", answer "sentInvitationsReceived" Server "failed to get sent invitations: " (ask Sessions.sentInvitations) )
        , ( "inviteUser", answer "inviteResult" Server "failed to create invitation: " (Ask (D.map2 (\id user -> Sessions.invite { sessionId = id, userProfileId = user }) sessionId (text "userProfileId"))) )
        , ( "acceptInvitation", answer "invitationAccepted" Server "failed to accept invitation: " (Ask (D.map Sessions.accept (text "invitationId"))) )
        , ( "declineInvitation", answer "invitationDeclined" Server "failed to decline invitation: " (Ask (D.map Sessions.decline (text "invitationId"))) )
        , ( "cancelSentInvitation", answer "sentInvitationCanceled" Server "failed to decline invitation: " (Ask (D.map Sessions.decline (text "invitationId"))) )

        -- Rules and players
        , ( "getRules", answer "rulesReceived" Session "failed to get rules: " (inSession Sessions.rules) )
        , ( "setRules", answer "rulesSet" Server "failed to set rules: " (Ask (D.map2 (\id rules -> Sessions.setRules { sessionId = id, rules = rules }) sessionId (D.field "rules" Sessions.rulesToNeper))) )
        , ( "setDeadline", answer "deadlineSet" Server "failed to set deadline: " (Ask (D.map3 (\id minutes replace -> Sessions.setDeadline { sessionId = id, minutes = minutes, replaceMissing = replace }) sessionId (D.field "minutes" D.int) (D.field "replaceMissing" D.bool))) )
        , ( "startGame", answer "gameStarted" Server "failed to start game: " (inSession Sessions.start) )
        , ( "reorderPlayers", answer "playersReordered" Server "failed to reorder players: " (Ask (D.map2 (\id players -> Sessions.reorder { sessionId = id, players = players }) sessionId (D.field "playerOrders" (D.list (D.map2 Tuple.pair (text "userProfileId") playerOrder))))) )
        , ( "addBotPlayer", answer "botPlayerAdded" Server "failed to add bot player: " (Ask (D.map3 (\id race level -> Sessions.addBot { sessionId = id, raceId = race, level = level }) sessionId (text "raceId") (D.field "botLevel" D.int))) )
        , ( "removeBotPlayer", answer "botPlayerRemoved" Server "failed to remove bot player: " (Ask (D.map2 (\id race -> Sessions.removeBot { sessionId = id, playerRaceId = race }) sessionId (text "playerRaceId"))) )
        , ( "getPlayerControl", answer "playerControlReceived" Session "failed to get player control status: " (inSession Sessions.control) )
        , ( "switchPlayerToAI", answer "switchToAIResult" Server "failed to switch player to AI: " (Ask (D.map3 (\id order aiType -> Sessions.switchToAI { sessionId = id, playerOrder = order, aiType = aiType }) sessionId playerOrder (text "aiType"))) )
        , ( "switchPlayerToHuman", answer "switchToHumanResult" Server "failed to switch player to human: " (Ask (D.map2 (\id order -> Sessions.switchToHuman { sessionId = id, playerOrder = order }) sessionId playerOrder)) )

        -- Races
        , ( "getRaces", answer "racesReceived" Server "failed to get races: " (ask Races.list) )
        , ( "uploadRace", answer "raceUploaded" Server "failed to upload race: " (ChooseFile [ ".r1" ] (D.succeed Races.add)) )
        , ( "uploadAndSetSessionRace", answer "uploadAndSetSessionRaceResult" Server "failed to set session race: " (ChooseFile [ ".r1" ] (D.map Races.addAndChoose sessionId)) )
        , ( "downloadRace", answer "raceDownloaded" Nothing_ "failed to download race: " (Ask (D.map Races.download (text "raceId"))) )
        , ( "deleteRace", answer "raceDeleted" Server "failed to delete race: " (Ask (D.map Races.delete (text "raceId"))) )
        , ( "setSessionRace", answer "sessionRaceSet" Server "failed to set session race: " (Ask (D.map2 (\id race -> Races.choose { sessionId = id, raceId = race }) sessionId (text "raceId"))) )
        , ( "getSessionPlayerRace", answer "sessionPlayerRaceReceived" Session "failed to get session player race: " (inSession Races.chosen) )
        , ( "setPlayerReady", answer "playerReadyResult" Server "failed to set player ready state: " (Ask (D.map2 (\id ready -> Races.setReady { sessionId = id, ready = ready }) sessionId (D.field "ready" D.bool))) )

        -- Race builder
        , ( "validateRaceConfig", answer "raceBuilderValidation" Server "" (Ask (D.map Races.check config)) )
        , ( "getRaceTemplate", answer "raceTemplateReceived" Server "" (Ask (D.map Races.template (text "templateName"))) )
        , ( "loadRaceFileConfig", answer "raceFileConfigLoaded" Server "failed to load race: " (Ask (D.map Races.read (text "raceId"))) )
        , ( "buildAndSaveRace", answer "raceBuilderSaved" Server "" (Ask (D.map2 (\race id -> Races.build { config = race, sessionId = id }) config (Json.maybe "sessionId" D.string))) )

        -- Turns
        , ( "getTurn", answer "turnReceived" Server "failed to get turn files: " (Ask (D.map2 (\id year -> Turns.get { sessionId = id, year = year }) sessionId (D.field "year" D.int))) )
        , ( "getLatestTurn", answer "latestTurnReceived" Server "failed to get latest turn files: " (inSession Turns.latest) )
        , ( "getOrdersStatus", answer "ordersStatusReceived" Server "failed to get orders status: " (inSession Turns.ordersStatus) )
        , ( "getTurnFailure", answer "turnFailureReceived" Session "failed to get turn failure: " (inSession Turns.failure) )
        , ( "unblockTurn", answer "turnUnblocked" Server "failed to unblock turn: " (Ask (D.map3 (\id year orders -> Turns.unblock { sessionId = id, year = year, discarded = orders }) sessionId (D.field "year" D.int) (D.field "discardOrders" (D.list D.int)))) )
        , ( "getFileAccesses", answer "fileAccessesReceived" Session "failed to get file accesses: " (inSession Turns.fileAccesses) )
        , ( "downloadSessionBackup", answer "sessionBackupDownloaded" Server "failed to get session files: " (inSession Turns.backup) )
        , ( "downloadHistoricBackup", answer "historicBackupDownloaded" Server "failed to download historic backup: " (inSession Turns.history) )
        , ( "openPlay", answer "playOpened" Nothing_ "" (OpenPlay sessionId) )

        -- The page
        , ( "getAppSettings", answer "appSettingsReceived" Nothing_ "" Settings )
        , ( "setZoomLevel", answer "zoomLevelSet" Nothing_ "" Zoom )
        , ( "clearSelection", silent (Browser "clearSelection") )
        , ( "copyToClipboard", silent (Browser "copy") )

        -- Not of astrum: the frame that plays the turns asks for a token
        , ( "getToken", answer "tokenReceived" Id "" (ask (\{ token } -> Task.succeed (Answer (E.string token)))) )
        ]


answer : String -> Repeats -> String -> Action -> Port
answer name repeats problem action =
    { answer = Just name, repeats = repeats, problem = problem, action = action }


silent : Action -> Port
silent action =
    { answer = Nothing, repeats = Nothing_, problem = "", action = action }


ask : (Access -> Reply) -> Action
ask =
    D.succeed >> Ask


inSession : (String -> Access -> Reply) -> Action
inSession act =
    Ask (D.map act sessionId)


config : Decoder D.Value
config =
    D.field "config" D.value


sessionId : Decoder String
sessionId =
    text "sessionId"


playerOrder : Decoder Int
playerOrder =
    D.field "playerOrder" D.int


text : String -> Decoder String
text name =
    D.field name D.string


credentials : Decoder { nickname : String, apikey : String }
credentials =
    D.map2 (\nickname apikey -> { nickname = nickname, apikey = apikey }) (text "username") (text "password")


registration : Decoder { nickname : String, email : String, message : String }
registration =
    D.map3 (\nickname email message -> { nickname = nickname, email = email, message = message })
        (text "nickname")
        (text "email")
        (Json.text "message")


{-| The fields of a question that its answer has too.
-}
repeated : Repeats -> D.Value -> List ( String, E.Value )
repeated repeats question =
    let
        field name =
            D.decodeValue (D.field name D.value) question
                |> Result.map (\value -> [ ( name, value ) ])
                |> Result.withDefault []
    in
    case repeats of
        Nothing_ ->
            []

        Id ->
            field "id"

        Session ->
            field "serverUrl" ++ field "sessionId"

        Server ->
            -- Some questions are only the address of the server
            D.decodeValue (D.oneOf [ D.string, text "serverUrl" ]) question
                |> Result.map (\url -> [ ( "serverUrl", E.string url ) ])
                |> Result.withDefault []


{-| What the page tells by itself, with the notifications of the server (Lobby.Notifications).
-}
events : { sessionsUpdated : String, connectionChanged : String, escapePressed : String }
events =
    { sessionsUpdated = "sessionsUpdated"
    , connectionChanged = "connectionChanged"
    , escapePressed = "escapePressed"
    }


{-| Ports that do nothing in a browser, and why. astrum hides what uses them, with its flag inBrowser.
-}
hidden : List ( String, List String )
hidden =
    [ ( "The page only knows the server it comes from"
      , [ "hasDefaultServer", "addDefaultServer", "addServer", "updateServer", "removeServer", "reorderServers" ]
            ++ [ "hasDefaultServerResult", "defaultServerAdded", "serverAdded", "serverUpdated", "serverRemoved" ]
            ++ [ "serversReordered" ]
      )
    , ( "There is no original Stars! nor game directory here"
      , [ "openGameDir", "launchStars", "checkHasStarsExe", "openStarsBrowserWindow" ]
            ++ [ "launchStarsResult", "hasStarsExeResult", "orderConflictReceived" ]
            ++ [ "selectServersDir", "setAutoDownloadStars", "setUseWine", "selectWinePrefixesDir" ]
            ++ [ "checkWineInstall", "checkNtvdmSupport", "setEnableBrowserStars" ]
            ++ [ "serversDirSelected", "autoDownloadStarsSet", "useWineSet", "winePrefixesDirSelected" ]
            ++ [ "wineInstallChecked", "ntvdmChecked", "enableBrowserStarsSet" ]
      )
    , ( "Our client shows the map"
      , [ "generateMap", "saveMap", "generateAnimatedMap", "saveGif", "requestFullscreen" ]
            ++ [ "mapGenerated", "mapSaved", "animatedMapGenerated", "gifSaved" ]
      )
    , ( "The browser already zooms with these keys", [ "zoomKeyPressed" ] )
    ]


{-| The ports that the interface of astrum really has, as Elm gives them to JavaScript: what it asks, and what it receives.
-}
type alias Ports =
    { asked : List String
    , received : List String
    }


{-| Ports that are not in the table, or not the right way: a new version of astrum needs work here.
-}
differences : Ports -> List String
differences ports =
    let
        ignored =
            List.concatMap Tuple.second hidden |> Set.fromList

        asks =
            Dict.keys answered |> Set.fromList

        tells =
            (List.filterMap .answer (Dict.values answered)
                ++ [ events.sessionsUpdated, events.connectionChanged, events.escapePressed ]
                ++ Notifications.ports
            )
                |> Set.fromList

        ours =
            Set.fromList
                ([ "getToken", "tokenReceived" ]
                    -- Those of Lobby: Elm mixes the ports of two programs that are compiled together
                    ++ [ "question", "answer", "browser", "heard", "computed" ]
                )

        tell problem names =
            Set.diff names (Set.union ignored ours) |> Set.toList |> List.map (\name -> problem ++ name)

        ( asked, received ) =
            ( Set.fromList ports.asked, Set.fromList ports.received )
    in
    tell "astrum asks, without an answer here: " (Set.diff asked asks)
        ++ tell "astrum expects, but never gets: " (Set.diff received tells)
        ++ tell "astrum never asks: " (Set.diff asks asked)
        ++ tell "astrum does not listen to: " (Set.diff tells received)
