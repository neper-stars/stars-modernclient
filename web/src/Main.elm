module Main exposing (main)

import Bridge exposing (RequestId)
import Browser
import Browser.Dom
import Command
import Draft exposing (Draft)
import Html exposing (Html, aside, button, div, h1, header, main_, nav, p, text)
import Html.Attributes exposing (attribute, class, classList, disabled)
import Html.Events exposing (onClick)
import Html.Lazy
import Json.Decode as Decode
import Keyboard
import Map
import Map.Object as Object exposing (Object)
import Messages
import Order exposing (Order)
import Production
import Race
import Report
import Research
import Review
import Scores
import Settings exposing (Settings)
import Settings.Storage exposing (Saved)
import Summary
import Task
import Technologies
import Toolbar
import Turn exposing (Economy, Planet, Turn)


main : Program Decode.Value Model Msg
main =
    Browser.element
        { init = init
        , update = update
        , subscriptions = subscriptions
        , view = view
        }


{-| When the host does not let the player choose a turn, it only has one: it opens at start.
-}
init : Decode.Value -> ( Model, Cmd Msg )
init flags =
    let
        choosesTurn =
            Decode.decodeValue (Decode.field "choosesTurn" Decode.bool) flags |> Result.withDefault True

        saved =
            Decode.decodeValue (Decode.field "settings" Decode.value) flags |> Result.withDefault flags

        submits =
            Decode.decodeValue (Decode.field "submits" Decode.bool) flags |> Result.withDefault False

        model =
            { choosesTurn = choosesTurn, submits = submits, lastRequest = Bridge.first, opening = Bridge.first, previewing = Bridge.first, submitting = Nothing, dialog = NoDialog, loading = False, problem = Nothing, saved = Settings.Storage.decode saved, settings = Settings.init, game = Nothing, page = MapPage, report = Report.init, scores = Scores.init, research = Research.init, technologies = Technologies.init }
    in
    if choosesTurn then
        ( model, Cmd.none )

    else
        update OpenTurn model


{-| `opening` is the last request for a turn, and `previewing` the last one for a preview: the answers to the others are
ignored. `submitting` is Nothing when the orders are not being sent. `submits` is false when the host cannot send them.
-}
type alias Model =
    { choosesTurn : Bool
    , submits : Bool
    , lastRequest : RequestId
    , opening : RequestId
    , previewing : RequestId
    , submitting : Maybe RequestId
    , dialog : Dialog
    , loading : Bool
    , problem : Maybe String
    , saved : Saved
    , settings : Settings
    , game : Maybe Game
    , page : Page
    , report : Report.State
    , scores : Scores.State
    , research : Research.State
    , technologies : Technologies.State
    }


type Dialog
    = NoDialog
    | ReviewDialog
    | ProductionDialog Producing


{-| The planet as it was when the dialog opened, and what the player did since.
-}
type alias Producing =
    { planet : Planet
    , economy : Economy
    , state : Production.State
    }


type Page
    = MapPage
    | ReportPage Report.Kind
    | ScoresPage
    | ResearchPage
    | TechnologiesPage
    | RacePage


{-| `received` is what the server gave, and `turn` is the same with the orders of the draft. `shown` is this one without
what the settings hide. It is kept because the map is drawn again when it is another value. `waypoint` is the selected
one of the fleet that receives the orders.
-}
type alias Game =
    { received : Turn
    , draft : Draft
    , turn : Turn
    , shown : Turn
    , map : Map.Model
    , messages : Messages.State
    , waypoint : Int
    }


type Msg
    = OpenTurn
    | GotAnswer RequestId (Result Bridge.Error Bridge.Answer)
    | GotInvalidAnswer String
    | MapMsg Map.Msg
    | Select Object
    | SelectAndReveal Object
    | SelectWaypoint Int
    | GoTo Messages.Target
    | Show Page
    | SortReport Report.State
    | ChangeScores Scores.State
    | ChangeResearch Research.State
    | ChangeTechnologies Technologies.State
    | ShowTechnology String
    | MoveMessage Messages.Move
    | ShowAllMessages Bool
    | FilterMessages Turn.Message Bool
    | SetSettings Settings
    | KeyPressed Keyboard.Action
    | Give Order
    | Undo
    | Review
    | CloseDialog
    | Submit
    | OpenProduction Planet
    | ChangeProduction Production.Msg
    | AcceptProduction
    | AcceptProductionAndOpen Planet
    | NoOp


subscriptions : Model -> Sub Msg
subscriptions model =
    Sub.batch
        [ Bridge.responses GotAnswer GotInvalidAnswer
        , if model.game == Nothing then
            Sub.none

          else
            Sub.batch
                [ Sub.map MapMsg Map.subscriptions
                , if model.page == MapPage && model.dialog == NoDialog then
                    Sub.map KeyPressed Keyboard.subscription

                  else
                    Sub.none
                ]
        ]


update : Msg -> Model -> ( Model, Cmd Msg )
update msg model =
    case msg of
        OpenTurn ->
            let
                id =
                    Bridge.next model.lastRequest
            in
            ( { model | lastRequest = id, opening = id, loading = True, problem = Nothing }, Bridge.loadTurn id )

        GotAnswer id (Ok (Bridge.Loaded { turn, draft })) ->
            if id == model.opening then
                open turn draft model

            else
                ( model, Cmd.none )

        GotAnswer id (Ok (Bridge.Previewed changes)) ->
            if id == model.previewing then
                ( { model | game = Maybe.map (\game -> setTurn model.settings (Turn.apply changes game.received) game) model.game }, Cmd.none )

            else
                ( model, Cmd.none )

        GotAnswer _ (Ok Bridge.Saved) ->
            ( model, Cmd.none )

        GotAnswer _ (Ok Bridge.Submitted) ->
            keepDraft { model | submitting = Nothing, game = Maybe.map (\game -> { game | draft = Draft.submit game.draft }) model.game }

        GotAnswer id (Err error) ->
            if id == model.opening then
                ( { model
                    | loading = False
                    , problem =
                        if error.code == "cancelled" then
                            Nothing

                        else
                            Just error.message
                  }
                , Cmd.none
                )

            else if Just id == model.submitting then
                ( { model | submitting = Nothing, problem = Just error.message }, Cmd.none )

            else
                ( { model | problem = Just error.message }, Cmd.none )

        GotInvalidAnswer message ->
            ( { model | loading = False, problem = Just message }, Cmd.none )

        MapMsg mapMsg ->
            case model.game of
                Just game ->
                    let
                        ( map, cmd ) =
                            Map.update game.shown mapMsg game.map
                    in
                    if Map.place map == Map.place game.map then
                        ( { model | game = Just (setMap map game) }, Cmd.map MapMsg cmd )

                    else
                        save { model | game = Just (setMap map game) }
                            |> Tuple.mapSecond (\saving -> Cmd.batch [ saving, Cmd.map MapMsg cmd ])

                Nothing ->
                    ( model, Cmd.none )

        Select object ->
            ( { model | game = Maybe.map (\game -> setMap (Map.select game.turn object game.map) game) model.game }, Cmd.none )

        SelectWaypoint waypoint ->
            ( { model | game = Maybe.map (\game -> { game | waypoint = waypoint }) model.game }, Cmd.none )

        SelectAndReveal object ->
            update (Select object) { model | page = MapPage } |> Tuple.first |> update (MapMsg Map.reveal)

        GoTo (Messages.OnMap object) ->
            update (SelectAndReveal object) model

        GoTo (Messages.Place place) ->
            case model.game |> Maybe.andThen (\{ turn } -> Object.at place turn |> List.head) of
                Just object ->
                    update (SelectAndReveal object) model

                Nothing ->
                    update (MapMsg (Map.show place)) { model | page = MapPage }

        GoTo Messages.BattlesReport ->
            update (Show (ReportPage Report.Battles)) model

        GoTo Messages.ScoresReport ->
            update (Show ScoresPage) model

        GoTo Messages.ResearchDialog ->
            update (Show ResearchPage) model

        GoTo (Messages.Browser name) ->
            update (ShowTechnology name) model

        Show page ->
            ( { model | page = page }, Cmd.none )

        SortReport report ->
            ( { model | report = report }, Cmd.none )

        ChangeScores scores ->
            ( { model | scores = scores }, Cmd.none )

        ChangeResearch research ->
            ( { model | research = research }, Cmd.none )

        ChangeTechnologies technologies ->
            ( { model | technologies = technologies }, Cmd.none )

        ShowTechnology name ->
            ( { model | technologies = Technologies.only name, page = TechnologiesPage }, Cmd.none )

        MoveMessage direction ->
            ( { model | game = Maybe.map (\game -> { game | messages = Messages.move game.turn.messages direction game.messages }) model.game }, Cmd.none )

        ShowAllMessages all ->
            ( { model | game = Maybe.map (\game -> { game | messages = Messages.showAll game.turn.messages all game.messages }) model.game }, Cmd.none )

        FilterMessages message filtered ->
            save { model | game = Maybe.map (\game -> { game | messages = Messages.filter message filtered game.messages }) model.game }

        SetSettings settings ->
            save
                { model
                    | settings = settings
                    , game = Maybe.map (\game -> { game | shown = Settings.shown settings game.turn }) model.game
                }

        KeyPressed action ->
            press action model

        Give order ->
            give [ order ] model

        Undo ->
            changeDraft Draft.undo model

        Review ->
            ( { model | dialog = ReviewDialog }, focusDialog )

        CloseDialog ->
            preview { model | dialog = NoDialog }

        Submit ->
            case model.game of
                Just { draft } ->
                    let
                        id =
                            Bridge.next model.lastRequest
                    in
                    if canOrder model draft then
                        ( { model | lastRequest = id, submitting = Just id, problem = Nothing }, Bridge.submit id (Draft.orders draft) )

                    else
                        ( model, Cmd.none )

                Nothing ->
                    ( model, Cmd.none )

        OpenProduction { id } ->
            case model.game |> Maybe.andThen (.turn >> Turn.planetWith id) |> Maybe.andThen (\planet -> planet.economy |> Maybe.map (Tuple.pair planet)) of
                Just ( planet, economy ) ->
                    ( { model | dialog = ProductionDialog { planet = planet, economy = economy, state = Production.init economy } }, focusDialog )

                Nothing ->
                    ( model, Cmd.none )

        ChangeProduction change ->
            case model.dialog of
                ProductionDialog producing ->
                    preview { model | dialog = ProductionDialog { producing | state = Production.update producing.economy.products change producing.state } }

                _ ->
                    ( model, Cmd.none )

        AcceptProduction ->
            give (tentative model) { model | dialog = NoDialog }

        AcceptProductionAndOpen planet ->
            let
                ( accepted, cmd ) =
                    update AcceptProduction model

                ( opened, focus ) =
                    update (Select (Object.Planet planet)) accepted |> Tuple.first |> update (OpenProduction planet)
            in
            ( opened, Cmd.batch [ cmd, focus ] )

        NoOp ->
            ( model, Cmd.none )


open : Turn -> Result String Draft -> Model -> ( Model, Cmd Msg )
open turn saved model =
    let
        { settings, place, filters } =
            Settings.Storage.open turn model.saved

        ( map, cmd ) =
            Map.init turn place

        game =
            { received = turn
            , draft = Result.withDefault Draft.empty saved
            , turn = turn
            , shown = Settings.shown settings turn
            , map = map
            , messages = Messages.init filters turn.messages
            , waypoint = 0
            }

        ( opened, previewing ) =
            preview
                { model
                    | loading = False
                    , settings = settings
                    , dialog = NoDialog
                    , submitting = Nothing
                    , game = Just game
                    , problem =
                        case saved of
                            Ok _ ->
                                Nothing

                            Err _ ->
                                Just "The orders that this browser saved for this year cannot be read: give them again."
                }
    in
    ( opened, Cmd.batch [ Cmd.map MapMsg cmd, previewing ] )


setTurn : Settings -> Turn -> Game -> Game
setTurn settings turn game =
    { game | turn = turn, shown = Settings.shown settings turn, map = Map.refresh turn game.map }


focusDialog : Cmd Msg
focusDialog =
    Browser.Dom.focus "dialog" |> Task.attempt (always NoOp)



-- ORDERS


{-| Orders do not change while they are sent, nor after.
-}
canOrder : Model -> Draft -> Bool
canOrder model draft =
    model.submitting == Nothing && not (Draft.submitted draft)


give : List Order -> Model -> ( Model, Cmd Msg )
give orders model =
    if List.isEmpty orders then
        preview model

    else
        changeDraft (Draft.give orders) model


changeDraft : (Draft -> Draft) -> Model -> ( Model, Cmd Msg )
changeDraft change model =
    case model.game of
        Just game ->
            if canOrder model game.draft then
                let
                    ( previewed, previewing ) =
                        preview { model | problem = Nothing, game = Just { game | draft = change game.draft } }

                    ( kept, keeping ) =
                        keepDraft previewed
                in
                ( kept, Cmd.batch [ previewing, keeping ] )

            else
                ( model, Cmd.none )

        Nothing ->
            ( model, Cmd.none )


keepDraft : Model -> ( Model, Cmd Msg )
keepDraft model =
    case model.game of
        Just { draft } ->
            let
                id =
                    Bridge.next model.lastRequest
            in
            ( { model | lastRequest = id }, Bridge.saveDraft id draft )

        Nothing ->
            ( model, Cmd.none )


{-| What the open dialog would order. The player sees its effects before they accept it.
-}
tentative : Model -> List Order
tentative model =
    case model.dialog of
        ProductionDialog { planet, economy, state } ->
            Production.orders planet economy state

        _ ->
            []


{-| Asks the engine for the turn with the orders. Without any, it is the one of the server.
-}
preview : Model -> ( Model, Cmd Msg )
preview model =
    case model.game of
        Just game ->
            let
                id =
                    Bridge.next model.lastRequest

                orders =
                    Draft.orders game.draft ++ tentative model

                asked =
                    { model | lastRequest = id, previewing = id }
            in
            if List.isEmpty orders then
                ( { asked
                    | game =
                        if game.turn == game.received then
                            Just game

                        else
                            Just (setTurn model.settings game.received game)
                  }
                , Cmd.none
                )

            else
                ( asked, Bridge.preview id orders )

        Nothing ->
            ( model, Cmd.none )


{-| Another object that receives the orders has other waypoints.
-}
setMap : Map.Model -> Game -> Game
setMap map game =
    { game
        | map = map
        , waypoint =
            if Map.commanded map == Map.commanded game.map then
                game.waypoint

            else
                0
    }


{-| Settings are only changed when a game is open.
-}
save : Model -> ( Model, Cmd Msg )
save model =
    case model.game of
        Just { turn, map, messages } ->
            let
                saved =
                    Settings.Storage.remember turn { settings = model.settings, place = Map.place map, filters = messages.filters } model.saved
            in
            ( { model | saved = saved }, Bridge.saveSettings (Settings.Storage.encode saved) )

        Nothing ->
            ( model, Cmd.none )


press : Keyboard.Action -> Model -> ( Model, Cmd Msg )
press action model =
    case action of
        Keyboard.SetView wanted ->
            let
                settings =
                    model.settings
            in
            update (SetSettings { settings | view = wanted }) model

        Keyboard.Flip switch ->
            update (SetSettings (Settings.flip switch model.settings)) model

        Keyboard.ZoomIn ->
            update (MapMsg Map.zoomIn) model

        Keyboard.ZoomOut ->
            update (MapMsg Map.zoomOut) model

        Keyboard.Pan x y ->
            update (MapMsg (Map.pan (x / 5) (y / 5))) model

        Keyboard.Locate ->
            update (MapMsg Map.locate) model

        Keyboard.MoveMessage direction ->
            update (MoveMessage direction) model

        Keyboard.GotoMessage ->
            case model.game |> Maybe.andThen (\{ turn, messages } -> Messages.current turn.messages messages |> Maybe.andThen (Messages.target turn)) of
                Just target ->
                    update (GoTo target) model

                Nothing ->
                    ( model, Cmd.none )

        Keyboard.SelectFirst ->
            case model.game |> Maybe.andThen (\{ turn, map } -> Object.first (Map.selected map) turn) of
                Just object ->
                    update (Select object) model |> Tuple.first |> update (MapMsg Map.reveal)

                Nothing ->
                    ( model, Cmd.none )



-- VIEW


view : Model -> Html Msg
view model =
    div [ class "h-dvh flex flex-col bg-base-100 text-base-content" ]
        [ header [ class "flex flex-wrap items-center gap-x-4 gap-y-1 px-4 py-2 bg-base-300" ]
            [ h1 [ class "text-lg font-bold" ]
                [ text (model.game |> Maybe.map (\{ turn } -> turn.game) |> Maybe.withDefault "Stars!") ]
            , model.game |> Maybe.map (\{ turn } -> p [] [ text ("Year: " ++ String.fromInt turn.year) ]) |> Maybe.withDefault (text "")
            , if model.game == Nothing then
                text ""

              else
                nav [ class "join max-md:order-last max-w-full overflow-x-auto" ] [ viewTab model.page MapPage "Scanner", viewTab model.page (ReportPage Report.Planets) "Planets", viewTab model.page (ReportPage Report.Fleets) "Fleets", viewTab model.page (ReportPage Report.OthersFleets) "Others' Fleets", viewTab model.page (ReportPage Report.Battles) "Battles", viewTab model.page ScoresPage "Score", viewTab model.page ResearchPage "Research", viewTab model.page TechnologiesPage "Technology Browser", viewTab model.page RacePage "Race" ]
            , model.game |> Maybe.map (viewOrders model) |> Maybe.withDefault (text "")
            , if model.choosesTurn then
                viewOpen model "Open..."

              else if model.problem /= Nothing && model.game == Nothing then
                viewOpen model "Retry"

              else
                text ""
            ]
        , model.problem
            |> Maybe.map (\message -> p [ class "alert alert-error rounded-none", attribute "role" "alert" ] [ text message ])
            |> Maybe.withDefault (text "")
        , case model.game of
            Just game ->
                div [ class "grow min-h-0 relative flex flex-col" ]
                    [ viewGame model game
                    , -- Over the map, that keeps its size and its place
                      case model.page of
                        MapPage ->
                            text ""

                        ReportPage kind ->
                            div [ class "absolute inset-0 z-10" ] [ Report.view { sort = SortReport, select = SelectAndReveal, show = Messages.Place >> GoTo } game.turn model.report kind ]

                        ScoresPage ->
                            div [ class "absolute inset-0 z-10" ] [ Scores.view ChangeScores game.turn model.scores ]

                        ResearchPage ->
                            div [ class "absolute inset-0 z-10" ] [ Research.view { change = ChangeResearch, show = ShowTechnology, order = ifOrders model game (Order.ChangeResearch >> Give) } game.turn model.research ]

                        TechnologiesPage ->
                            div [ class "absolute inset-0 z-10" ] [ Technologies.view ChangeTechnologies game.turn model.technologies ]

                        RacePage ->
                            div [ class "absolute inset-0 z-10" ] [ Race.view game.turn ]
                    ]

            Nothing ->
                main_ [ class "p-8 opacity-70" ]
                    [ text
                        (if model.loading then
                            "Loading game..."

                         else if not model.choosesTurn then
                            ""

                         else
                            "Choose the map (.xy) and the turn (.m1 to .m16) of a game. Add your history (.h1 to .h16) for the reports of the earlier years."
                        )
                    ]
        , model.game |> Maybe.map (viewDialog model) |> Maybe.withDefault (text "")
        ]


ifOrders : Model -> Game -> a -> Maybe a
ifOrders model { draft } value =
    if canOrder model draft then
        Just value

    else
        Nothing


viewOrders : Model -> Game -> Html Msg
viewOrders model { draft } =
    div [ class "join ml-auto" ]
        [ button [ class "join-item btn btn-sm", onClick Undo, disabled (not (canOrder model draft && Draft.canUndo draft)) ] [ text "Undo" ]
        , button [ class "join-item btn btn-sm", onClick Review ]
            [ text
                (if Draft.submitted draft then
                    "Turn Submitted"

                 else
                    (if model.submits then
                        "Submit Turn"

                     else
                        "Orders"
                    )
                        ++ (case List.length (Draft.orders draft) of
                                0 ->
                                    ""

                                count ->
                                    " (" ++ String.fromInt count ++ ")"
                           )
                )
            ]
        ]


viewDialog : Model -> Game -> Html Msg
viewDialog model game =
    case model.dialog of
        NoDialog ->
            text ""

        ReviewDialog ->
            Review.view
                { close = CloseDialog
                , undo =
                    if Draft.canUndo game.draft then
                        Just Undo

                    else
                        Nothing
                , submit =
                    if model.submits && not (Draft.submitted game.draft) then
                        Just Submit

                    else
                        Nothing
                , sending = model.submitting /= Nothing
                , submitted = Draft.submitted game.draft
                , problem = model.problem
                }
                game.turn
                (Draft.orders game.draft)

        ProductionDialog { planet, economy, state } ->
            let
                now =
                    Turn.planetWith planet.id game.turn |> Maybe.withDefault planet

                ( previous, next ) =
                    Report.neighbours game.turn model.report (Object.Planet now)

                goTo object =
                    case object of
                        Just (Object.Planet other) ->
                            Just (AcceptProductionAndOpen other)

                        _ ->
                            Nothing

                present =
                    Maybe.withDefault economy now.economy
            in
            Production.view { change = ChangeProduction, ok = AcceptProduction, cancel = CloseDialog, previous = goTo previous, next = goTo next } planet present state


viewOpen : Model -> String -> Html Msg
viewOpen model name =
    button [ class "btn btn-primary btn-sm", classList [ ( "ml-auto", model.game == Nothing ) ], onClick OpenTurn, disabled model.loading ] [ text name ]


viewTab : Page -> Page -> String -> Html Msg
viewTab current page name =
    button
        [ class "join-item btn btn-sm"
        , classList [ ( "btn-primary", current == page ) ]
        , attribute "aria-current"
            (if current == page then
                "page"

             else
                "false"
            )
        , onClick (Show page)
        ]
        [ text name ]


{-| The command pane is on the left of wide screens, and under the summary of the others.
-}
viewGame : Model -> Game -> Html Msg
viewGame model ({ turn, shown, map, messages, waypoint } as game) =
    let
        { settings, report } =
            model
    in
    main_ [ class "grow min-h-0 flex max-md:flex-col" ]
        [ div [ class "grow min-w-0 min-h-0 flex flex-col xl:order-2" ]
            [ -- Lazy, or a movement of the mouse on the map erases what the player types in a field
              Html.map SetSettings (Html.Lazy.lazy2 Toolbar.view turn.designs settings)
            , div [ class "grow min-h-0" ] [ Html.map MapMsg (Map.view settings shown map) ]
            ]
        , div [ class "md:w-80 max-md:h-2/5 shrink-0 overflow-y-auto bg-base-200 xl:contents" ]
            [ aside [ class "p-4 xl:order-3 xl:w-80 xl:shrink-0 xl:overflow-y-auto xl:bg-base-200" ]
                [ Messages.view { move = MoveMessage, showAll = ShowAllMessages, filter = FilterMessages, goto = GoTo } turn messages
                , case Map.selected map of
                    Just object ->
                        Summary.view Select settings.mineralScale turn object

                    Nothing ->
                        p [ class "font-bold" ] [ text (Turn.playerName turn turn.player) ]
                ]
            , case Map.commanded map of
                Just object ->
                    let
                        ( previous, next ) =
                            Report.neighbours turn report object
                    in
                    div [ class "p-4 xl:order-1 xl:w-72 xl:shrink-0 xl:overflow-y-auto xl:bg-base-200" ]
                        [ Command.view { select = SelectAndReveal, selectWaypoint = SelectWaypoint, previous = previous, next = next, waypoint = waypoint, production = ifOrders model game { change = OpenProduction, clear = \planet -> Give (Order.ChangeQueue planet.id []) } } turn object ]

                Nothing ->
                    text ""
            ]
        ]
