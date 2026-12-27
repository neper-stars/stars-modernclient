module Main exposing (main)

import Bridge exposing (RequestId)
import Browser
import Command
import Html exposing (Html, aside, button, div, h1, header, main_, nav, p, text)
import Html.Attributes exposing (attribute, class, classList, disabled)
import Html.Events exposing (onClick)
import Html.Lazy
import Json.Decode as Decode
import Keyboard
import Map
import Map.Object as Object exposing (Object)
import Messages
import Race
import Report
import Research
import Scores
import Settings exposing (Settings)
import Settings.Storage exposing (Saved)
import Summary
import Technologies
import Toolbar
import Turn exposing (Turn)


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

        model =
            { choosesTurn = choosesTurn, lastRequest = Bridge.first, loading = False, problem = Nothing, saved = Settings.Storage.decode saved, settings = Settings.init, game = Nothing, page = MapPage, report = Report.init, scores = Scores.init, research = Research.init, technologies = Technologies.init }
    in
    if choosesTurn then
        ( model, Cmd.none )

    else
        update OpenTurn model


type alias Model =
    { choosesTurn : Bool
    , lastRequest : RequestId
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


type Page
    = MapPage
    | ReportPage Report.Kind
    | ScoresPage
    | ResearchPage
    | TechnologiesPage
    | RacePage


{-| `waypoint` is the selected one of the fleet that receives the orders. `shown` is the turn without what the settings hide. It is kept because the map is drawn again when it is
another value.
-}
type alias Game =
    { turn : Turn
    , shown : Turn
    , map : Map.Model
    , messages : Messages.State
    , waypoint : Int
    }


type Msg
    = OpenTurn
    | GotTurn RequestId (Result Bridge.Error Turn)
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


subscriptions : Model -> Sub Msg
subscriptions model =
    Sub.batch
        [ Bridge.responses GotTurn GotInvalidAnswer
        , if model.game == Nothing then
            Sub.none

          else
            Sub.batch
                [ Sub.map MapMsg Map.subscriptions
                , if model.page == MapPage then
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
            ( { model | lastRequest = id, loading = True, problem = Nothing }, Bridge.loadTurn id )

        GotTurn id result ->
            if id /= model.lastRequest then
                ( model, Cmd.none )

            else
                case result of
                    Ok turn ->
                        let
                            { settings, place, filters } =
                                Settings.Storage.open turn model.saved

                            ( map, cmd ) =
                                Map.init turn place
                        in
                        ( { model | loading = False, settings = settings, game = Just { turn = turn, shown = Settings.shown settings turn, map = map, messages = Messages.init filters turn.messages, waypoint = 0 } }, Cmd.map MapMsg cmd )

                    Err error ->
                        if error.code == "cancelled" then
                            ( { model | loading = False }, Cmd.none )

                        else
                            ( { model | loading = False, problem = Just error.message }, Cmd.none )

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
            , if model.choosesTurn then
                viewOpen model "Open..."

              else if model.problem /= Nothing then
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
                    [ viewGame model.settings model.report game
                    , -- Over the map, that keeps its size and its place
                      case model.page of
                        MapPage ->
                            text ""

                        ReportPage kind ->
                            div [ class "absolute inset-0 z-10" ] [ Report.view { sort = SortReport, select = SelectAndReveal, show = Messages.Place >> GoTo } game.turn model.report kind ]

                        ScoresPage ->
                            div [ class "absolute inset-0 z-10" ] [ Scores.view ChangeScores game.turn model.scores ]

                        ResearchPage ->
                            div [ class "absolute inset-0 z-10" ] [ Research.view { change = ChangeResearch, show = ShowTechnology } game.turn model.research ]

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
        ]


viewOpen : Model -> String -> Html Msg
viewOpen model name =
    button [ class "btn btn-primary btn-sm ml-auto", onClick OpenTurn, disabled model.loading ] [ text name ]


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
viewGame : Settings -> Report.State -> Game -> Html Msg
viewGame settings report { turn, shown, map, messages, waypoint } =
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
                        [ Command.view { select = SelectAndReveal, selectWaypoint = SelectWaypoint, previous = previous, next = next, waypoint = waypoint } turn object ]

                Nothing ->
                    text ""
            ]
        ]
