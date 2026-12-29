port module Lobby exposing (main)

{-| Page of neper: play/lobby/. The interface is the one of astrum, another program of this page.

This program has no view. It answers what the interface asks through its ports, as the Go code of astrum does.
JavaScript only carries the questions and the answers from one program to the other.

The token and the API key are only kept in the model: they are gone when the page is closed.

-}

import Browser.Dom
import Browser.Events
import Dict exposing (Dict)
import File
import File.Download
import File.Select
import Json.Decode as D
import Json.Encode as E
import Lobby.Account as Account exposing (Player)
import Lobby.Api as Api exposing (Access, Done(..), Problem(..), Reply)
import Lobby.Notifications as Notifications
import Lobby.Table as Table exposing (Action(..))
import Platform
import Process
import Task
import Time
import Url


{-| A question of the interface: { port, data }.
-}
port question : (D.Value -> msg) -> Sub msg


{-| An answer, or an event, for the interface: { port, data }.
-}
port answer : E.Value -> Cmd msg


{-| What Elm cannot do: { task, value }.
-}
port browser : E.Value -> Cmd msg


{-| The notifications: { event, data }. event is "open", "message" or "close".
-}
port heard : (D.Value -> msg) -> Sub msg


{-| Answers of the engine: { id, result }. result is { ok } with JSON, or { error : { message } }.
-}
port computed : (D.Value -> msg) -> Sub msg


type alias Question =
    { name : String
    , data : D.Value
    }


type alias Credentials =
    { nickname : String
    , apikey : String
    }


type alias Model =
    { server : String -- address of neper, without a / at the end
    , zoom : Int
    , account : Maybe SignedIn
    , registered : Maybe Credentials -- to connect when the dialog of the registration closes
    , approved : Bool -- just now: the interface disconnects and connects again, to get the new rights
    , visible : Bool
    , listening : Listening
    , computing : Dict Int ( Question, D.Value -> Reply ) -- what waits for the engine
    , computations : Int
    }


{-| To the notifications of neper.
-}
type Listening
    = Heard
    | Deaf Int -- how many times the connection failed


type alias SignedIn =
    { player : Player
    , credentials : Credentials
    , expiry : Int -- of the token, in ms
    , waiting : Maybe (List ( Question, Access -> Reply )) -- for a new token, the last one first
    }


type Msg
    = Asked D.Value
    | Connected Question Credentials (Result Problem ( Time.Posix, Player ))
    | RegisterDone Question Credentials (Result Problem Account.Registered)
    | Chosen Question (String -> Access -> Reply) File.File
    | Ready Question (Access -> Reply) Time.Posix
    | Renewed Credentials (Result Problem ( Time.Posix, String ))
    | Replied Question (Result Problem Done)
    | Tick
    | Event D.Value
    | Computed D.Value
    | ListenAgain Credentials
    | VisibilityChanged Browser.Events.Visibility
    | Escape (Result Browser.Dom.Error ())
    | KeyDown String


main : Program Flags Model Msg
main =
    Platform.worker { init = init, update = update, subscriptions = subscriptions }


{-| ports: those of the interface.
-}
type alias Flags =
    { server : String
    , zoom : Int
    , ports : Table.Ports
    }


init : Flags -> ( Model, Cmd Msg )
init { server, zoom, ports } =
    ( { server = server, zoom = zoom, account = Nothing, registered = Nothing, approved = False, visible = True, listening = Deaf 0, computing = Dict.empty, computations = 0 }
    , Table.differences ports |> List.map (E.string >> inBrowser "problem") |> Cmd.batch
    )


subscriptions : Model -> Sub Msg
subscriptions model =
    Sub.batch
        [ question Asked
        , heard Event
        , computed Computed
        , Browser.Events.onVisibilityChange VisibilityChanged
        , Browser.Events.onKeyDown (D.map KeyDown (D.field "key" D.string))

        -- As astrum does when it gets no notifications
        , if model.visible && model.account /= Nothing && model.listening /= Heard then
            Time.every 30000 (\_ -> Tick)

          else
            Sub.none
        ]


apiOf : Model -> String
apiOf { server } =
    server ++ "/api/v1"


{-| neper gives tokens for 5 minutes. They are replaced a little before.
-}
lifetime : Int
lifetime =
    (5 * 60 - 30) * 1000


notConnected : Problem
notConnected =
    Other "not connected to server"


update : Msg -> Model -> ( Model, Cmd Msg )
update msg model =
    case msg of
        Asked value ->
            case D.decodeValue (D.map2 Question (D.field "port" D.string) (D.field "data" D.value)) value of
                Ok asked ->
                    case Dict.get asked.name Table.answered of
                        Just { action } ->
                            act asked action model

                        Nothing ->
                            ( model, Cmd.none )

                Err _ ->
                    ( model, Cmd.none )

        Connected asked credentials (Ok ( now, player )) ->
            ( { model
                | account =
                    Just
                        { player = player
                        , credentials = credentials
                        , expiry = Time.posixToMillis now + lifetime
                        , waiting = Nothing
                        }
                , listening = Deaf 0
              }
            , Cmd.batch [ reply asked (Ok (Account.connected player)), listen ]
            )

        Connected asked _ (Err problem) ->
            ( model, reply asked (Err problem) )

        RegisterDone asked { nickname } (Ok result) ->
            ( { model | registered = Just { nickname = nickname, apikey = result.apikey } }
            , reply asked (Ok (Account.registered { result | nickname = nickname }))
            )

        RegisterDone asked _ (Err problem) ->
            ( model, reply asked (Err problem) )

        Chosen asked toReply file ->
            ( model
            , File.toUrl file
                -- data:TYPE;base64,CONTENT
                |> Task.map (String.split "," >> List.drop 1 >> String.concat)
                |> Task.andThen (\content -> Time.now |> Task.map (Ready asked (toReply content)))
                |> Task.perform identity
            )

        Ready asked toReply now ->
            withToken asked toReply now model

        Renewed credentials result ->
            case model.account of
                Just account ->
                    if account.credentials == credentials then
                        renewed account result model

                    else
                        ( model, Cmd.none )

                Nothing ->
                    ( model, Cmd.none )

        Replied asked result ->
            replied asked result model

        Tick ->
            ( model, sessionsUpdated model )

        Event value ->
            case D.decodeValue (D.map2 Tuple.pair (D.field "event" D.string) (D.field "data" D.value)) value of
                Ok ( "open", _ ) ->
                    -- What changed since the list was read was not told
                    ( { model | listening = Heard }, sessionsUpdated model )

                Ok ( "message", data ) ->
                    notified data model

                Ok ( "close", _ ) ->
                    deaf model

                _ ->
                    ( model, Cmd.none )

        Computed value ->
            case D.decodeValue (D.map2 Tuple.pair (D.field "id" D.int) (D.field "result" engineResult)) value of
                Ok ( id, answered ) ->
                    ( { model | computing = Dict.remove id model.computing }
                    , case ( Dict.get id model.computing, answered ) of
                        ( Just ( asked, next ), Ok found ) ->
                            Task.attempt (Replied asked) (next found)

                        ( Just ( asked, _ ), Err message ) ->
                            reply asked (Err (Other message))

                        ( Nothing, _ ) ->
                            Cmd.none
                    )

                Err _ ->
                    ( model, Cmd.none )

        ListenAgain credentials ->
            ( model
            , if Maybe.map .credentials model.account == Just credentials && model.listening /= Heard then
                listen

              else
                Cmd.none
            )

        VisibilityChanged Browser.Events.Visible ->
            -- A computer that slept may have lost the connection without knowing it
            ( { model | visible = True }, sessionsUpdated model )

        VisibilityChanged Browser.Events.Hidden ->
            ( { model | visible = False }, Cmd.none )

        KeyDown "Escape" ->
            -- While a game is shown, Escape must not close it
            ( model, Browser.Dom.getElement playFrame |> Task.map (\_ -> ()) |> Task.attempt Escape )

        KeyDown _ ->
            ( model, Cmd.none )

        Escape (Ok ()) ->
            ( model, Cmd.none )

        Escape (Err _) ->
            ( model, tell Table.events.escapePressed E.null )


{-| Identifier of the frame that plays the turns, in astrum.
-}
playFrame : String
playFrame =
    "stars-browser-iframe"


act : Question -> Action -> Model -> ( Model, Cmd Msg )
act asked action model =
    case action of
        Servers ->
            ( model
            , [ E.object
                    [ ( "url", E.string model.server )
                    , ( "name", E.string "Neper" )
                    , ( "hasCredentials", E.bool False )
                    , ( "isConnected", E.bool (model.account /= Nothing) )
                    , ( "order", E.int 0 )
                    ]
              ]
                |> E.list identity
                |> Ok
                |> reply asked
            )

        Connect decoder ->
            with decoder asked model (\credentials -> ( model, Cmd.batch [ signIn asked credentials model, askToNotify ] ))

        ConnectRegistered ->
            case model.registered of
                Just credentials ->
                    ( model, signIn asked credentials model )

                Nothing ->
                    ( model, reply asked (Err (Other "no saved credentials")) )

        Disconnect ->
            ( { model
                | account = Nothing
                , approved = False
                , registered =
                    if model.approved then
                        Maybe.map .credentials model.account

                    else
                        -- The player leaves: their key must not stay here
                        Nothing
              }
            , Cmd.batch [ stopListening, reply asked (Ok E.null) ]
            )

        Register decoder ->
            with decoder
                asked
                model
                (\form ->
                    ( model
                    , Cmd.batch
                        [ Account.register (apiOf model) form
                            |> Task.attempt (RegisterDone asked { nickname = form.nickname, apikey = "" })
                        , askToNotify
                        ]
                    )
                )

        ShowKey ->
            ( model
            , model.account
                |> Result.fromMaybe notConnected
                |> Result.map (.credentials >> .apikey >> E.string)
                |> reply asked
            )

        Settings ->
            ( model, reply asked (Ok (settings model.zoom)) )

        Zoom ->
            with D.int asked model <|
                \zoom ->
                    ( { model | zoom = zoom }
                    , Cmd.batch [ inBrowser "zoom" (E.int zoom), reply asked (Ok (settings zoom)) ]
                    )

        Browser task ->
            ( model, inBrowser task asked.data )

        OpenPlay decoder ->
            with decoder asked model <|
                \sessionId ->
                    ( model
                    , E.object
                        [ ( "serverUrl", E.string model.server )
                        , ( "url", E.string (model.server ++ "/play/?session=" ++ Url.percentEncode sessionId) )
                        ]
                        |> Ok
                        |> reply asked
                    )

        Ask decoder ->
            with decoder asked model (\toReply -> ( model, Task.perform (Ready asked toReply) Time.now ))

        ChooseFile kinds decoder ->
            with decoder asked model (\toReply -> ( model, File.Select.file kinds (Chosen asked toReply) ))


with : D.Decoder a -> Question -> Model -> (a -> ( Model, Cmd Msg )) -> ( Model, Cmd Msg )
with decoder asked model next =
    case D.decodeValue decoder asked.data of
        Ok value ->
            next value

        Err error ->
            ( model, reply asked (Err (Other (D.errorToString error))) )


{-| Only the zoom means something in a browser. The other fields are needed by the interface.
-}
settings : Int -> E.Value
settings zoom =
    E.object [ ( "serversDir", E.string "" ), ( "autoDownloadStars", E.bool False ), ( "zoomLevel", E.int zoom ) ]


signIn : Question -> Credentials -> Model -> Cmd Msg
signIn asked credentials model =
    Account.signIn (apiOf model) credentials
        |> Task.map2 Tuple.pair Time.now
        |> Task.attempt (Connected asked credentials)



-- TOKENS


withToken : Question -> (Access -> Reply) -> Time.Posix -> Model -> ( Model, Cmd Msg )
withToken asked toReply now model =
    case model.account of
        Nothing ->
            ( model, reply asked (Err notConnected) )

        Just account ->
            case account.waiting of
                Just others ->
                    ( { model | account = Just { account | waiting = Just (( asked, toReply ) :: others) } }, Cmd.none )

                Nothing ->
                    if Time.posixToMillis now < account.expiry then
                        ( model, call model account ( asked, toReply ) )

                    else
                        ( { model | account = Just { account | waiting = Just [ ( asked, toReply ) ] } }
                        , renew (apiOf model) account
                        )


call : Model -> SignedIn -> ( Question, Access -> Reply ) -> Cmd Msg
call model { player } ( asked, toReply ) =
    toReply { base = apiOf model, token = player.token, user = player.user } |> Task.attempt (Replied asked)


{-| With the API key when the token is too old to be renewed.
-}
renew : String -> SignedIn -> Cmd Msg
renew base { player, credentials } =
    Api.renew base player.token
        |> Task.onError
            (\problem ->
                case problem of
                    Unreachable ->
                        Task.fail problem

                    _ ->
                        Api.authenticate base credentials
            )
        |> Task.map2 Tuple.pair Time.now
        |> Task.attempt (Renewed credentials)


renewed : SignedIn -> Result Problem ( Time.Posix, String ) -> Model -> ( Model, Cmd Msg )
renewed ({ player } as account) result model =
    let
        questions =
            account.waiting |> Maybe.withDefault [] |> List.reverse

        refuse problem =
            List.map (\( asked, _ ) -> reply asked (Err problem)) questions
    in
    case result of
        Ok ( now, token ) ->
            let
                next =
                    { account
                        | player = { player | token = token }
                        , expiry = Time.posixToMillis now + lifetime
                        , waiting = Nothing
                    }
            in
            ( { model | account = Just next }, Cmd.batch (List.map (call model next) questions) )

        Err ((Status 401 _) as problem) ->
            -- The API key changed, or the account is gone
            ( { model | account = Nothing }
            , Cmd.batch
                (tell Table.events.connectionChanged
                    (E.object [ ( "serverUrl", E.string model.server ), ( "connected", E.bool False ) ])
                    :: stopListening
                    :: refuse problem
                )
            )

        Err problem ->
            ( { model | account = Just { account | waiting = Nothing } }, Cmd.batch (refuse problem) )


replied : Question -> Result Problem Done -> Model -> ( Model, Cmd Msg )
replied asked result model =
    case result of
        Ok (Answer value) ->
            ( model, reply asked (Ok value) )

        Ok (Save name content) ->
            ( model, Cmd.batch [ File.Download.bytes name "application/octet-stream" content, reply asked (Ok E.null) ] )

        Ok (NewKey apikey) ->
            let
                changed account =
                    { account | credentials = { nickname = account.credentials.nickname, apikey = apikey } }
            in
            ( { model | account = Maybe.map changed model.account, registered = Nothing }
            , reply asked (Ok (E.string apikey))
            )

        Ok (Listen token) ->
            ( model
            , inBrowser "listen"
                (E.object
                    [ ( "url", E.string (apiOf model ++ "/notifications") )
                    , ( "protocols", E.list E.string (Notifications.protocols token) )
                    ]
                )
            )

        Ok (Compute { name, argument } next) ->
            ( { model
                | computing = Dict.insert model.computations ( asked, next ) model.computing
                , computations = model.computations + 1
              }
            , inBrowser "compute"
                (E.object
                    [ ( "id", E.int model.computations )
                    , ( "name", E.string name )
                    , ( "argument", E.string (E.encode 0 argument) )
                    ]
                )
            )

        Ok (Notify { title, body }) ->
            ( model, inBrowser "notify" (E.object [ ( "title", E.string title ), ( "body", E.string body ) ]) )

        Err ((Status 401 _) as problem) ->
            -- The server does not know this token any more, for example after it started again
            ( { model | account = Maybe.map (\account -> { account | expiry = 0 }) model.account }
            , reply asked (Err problem)
            )

        Err problem ->
            if asked.name == listenQuestion.name then
                deaf model

            else
                ( model, reply asked (Err problem) )


{-| The engine gives its answers as the text of some JSON.
-}
engineResult : D.Decoder (Result String D.Value)
engineResult =
    D.oneOf
        [ D.at [ "error", "message" ] D.string |> D.map Err
        , D.field "ok" D.string |> D.map (D.decodeString D.value >> Result.mapError D.errorToString)
        ]



-- NOTIFICATIONS


{-| Not of the interface: its answer is for this program.
-}
listenQuestion : Question
listenQuestion =
    { name = "listen", data = E.null }


{-| With a token that is still valid.
-}
listen : Cmd Msg
listen =
    Task.perform (Ready listenQuestion (\{ token } -> Task.succeed (Listen token))) Time.now


stopListening : Cmd msg
stopListening =
    inBrowser "stopListening" E.null


{-| The browser asks the player, once, if they want to see them.
-}
askToNotify : Cmd msg
askToNotify =
    inBrowser "askToNotify" E.null


sessionsUpdated : Model -> Cmd msg
sessionsUpdated model =
    if model.account == Nothing then
        Cmd.none

    else
        tell Table.events.sessionsUpdated (E.string model.server)


{-| The connection is lost, or could not be made: try again later.
-}
deaf : Model -> ( Model, Cmd Msg )
deaf model =
    let
        failures =
            case model.listening of
                Heard ->
                    0

                Deaf before ->
                    before
    in
    case model.account of
        Just { credentials } ->
            ( { model | listening = Deaf (failures + 1) }
            , Process.sleep (toFloat (1000 * Notifications.retryDelay failures))
                |> Task.perform (\_ -> ListenAgain credentials)
            )

        Nothing ->
            ( model, Cmd.none )


notified : D.Value -> Model -> ( Model, Cmd Msg )
notified data model =
    case ( D.decodeValue D.string data |> Result.andThen (D.decodeString Notifications.decoder), model.account ) of
        ( Ok change, Just { player } ) ->
            ( { model | approved = model.approved || Notifications.approves player.user change }
            , Cmd.batch
                [ Notifications.forInterface model.server change
                    |> Maybe.map (\( name, value ) -> tell name value)
                    |> Maybe.withDefault Cmd.none
                , Notifications.forPlayer player.user change
                    |> Maybe.map (\toReply -> Task.perform (Ready { name = "notify", data = E.null } toReply) Time.now)
                    |> Maybe.withDefault Cmd.none
                ]
            )

        _ ->
            ( model, Cmd.none )



-- ANSWERS


reply : Question -> Result Problem E.Value -> Cmd msg
reply asked result =
    case Dict.get asked.name Table.answered |> Maybe.andThen (\found -> Maybe.map (Tuple.pair found) found.answer) of
        Just ( found, name ) ->
            tell name <|
                E.object <|
                    (case result of
                        Ok value ->
                            ( "ok", value )

                        Err problem ->
                            ( "error", E.string (found.problem ++ Api.problemText problem) )
                    )
                        :: Table.repeated found.repeats asked.data

        Nothing ->
            Cmd.none


tell : String -> E.Value -> Cmd msg
tell name data =
    answer (E.object [ ( "port", E.string name ), ( "data", data ) ])


inBrowser : String -> E.Value -> Cmd msg
inBrowser task value =
    browser (E.object [ ( "task", E.string task ), ( "value", value ) ])
