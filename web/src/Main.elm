module Main exposing (main)

import BattlePlans
import BattleVcr
import Bridge exposing (RequestId)
import Browser
import Browser.Dom
import Browser.Events
import Cargo
import Command
import Designer
import Dialog
import Diamond
import Draft exposing (Draft)
import Dump
import Explain
import File.Download
import Find
import Html exposing (Html, aside, button, div, h1, header, main_, nav, p, text)
import Html.Attributes exposing (attribute, class, classList, disabled, id)
import Html.Events exposing (onClick)
import Html.Lazy
import Json.Decode as Decode
import Keyboard
import Layout
import Letters
import Map
import Map.Object as Object exposing (Object)
import MapMode exposing (MapMode)
import MergeFleets
import Messages
import Order exposing (Order)
import Parameters
import Production
import Race
import Relations
import Rename
import Report
import Research
import Review
import Route
import Scores
import Settings exposing (Settings)
import Settings.Storage exposing (Saved)
import ShipTransfer
import Shortcuts
import Slots
import StatusBar
import Summary
import Table
import Task
import Technologies
import Templates exposing (Templates)
import Tiles
import Toolbar
import Turn exposing (Economy, Planet, Turn)
import ViewMenu
import ZipOrders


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

        generates =
            Decode.decodeValue (Decode.field "generates" Decode.bool) flags |> Result.withDefault False

        model =
            { choosesTurn = choosesTurn, submits = submits, generates = generates, lastRequest = Bridge.first, opening = Bridge.first, previewing = Bridge.first, drawing = Bridge.first, waiting = False, plotting = Nothing, queued = [], submitting = Nothing, dialog = NoDialog, diamond = Diamond.init, explained = Nothing, mode = MapMode.Select, loading = False, problem = Nothing, saved = Settings.Storage.decode saved, settings = Settings.init, game = Nothing, page = MapPage, columnMenu = Nothing, scores = Scores.init, technologies = Technologies.init, designer = Designer.init, drag = Nothing, border = Nothing, window = { width = 1280, height = 720 } }

        measured =
            Browser.Dom.getViewport |> Task.perform (\{ viewport } -> Resized viewport.width viewport.height)
    in
    if choosesTurn then
        ( model, measured )

    else
        update OpenTurn model |> Tuple.mapSecond (\opening -> Cmd.batch [ measured, opening ])


{-| `opening` is the last request for a turn, and `previewing` the last one for a preview, `drawing` the last one for the
figures of a design: the answers to the others are ignored. `submitting` is Nothing when the orders are not being sent. `submits` is false when the host cannot send them, and
`generates` is true when the host generates the next year as soon as it gets them.

What the player does to a fleet needs the turn with their last orders. Until the engine gives it (`waiting`), or the warp of a
new leg (`plotting`), it goes to `queued`. `mode` is what a click on the map does.

-}
type alias Model =
    { choosesTurn : Bool
    , submits : Bool
    , generates : Bool
    , lastRequest : RequestId
    , opening : RequestId
    , previewing : RequestId
    , drawing : RequestId
    , waiting : Bool
    , plotting : Maybe { id : RequestId, waypoint : Int }
    , queued : List Msg
    , submitting : Maybe RequestId
    , dialog : Dialog
    , diamond : Diamond.State
    , mode : MapMode
    , loading : Bool
    , problem : Maybe String
    , saved : Saved
    , settings : Settings
    , game : Maybe Game
    , page : Page
    , columnMenu : Maybe Table.Menu
    , scores : Scores.State
    , technologies : Technologies.State
    , designer : Designer.State
    , drag : Maybe Tiles.Drag
    , border : Maybe Layout.Drag
    , explained : Maybe Explain.Shown
    , window : { width : Float, height : Float }
    }


type Dialog
    = NoDialog
    | ReviewDialog
    | ProductionDialog Producing
    | CargoDialog Cargo.State
    | ShipsDialog ShipTransfer.State
    | MergeDialog MergeFleets.State
    | SaveLayoutDialog String
    | RenameDialog { fleet : Int, before : String, name : String }
    | ZipOrdersDialog ZipOrders.Editor
    | BattlePlansDialog BattlePlans.State
    | RelationsDialog
    | FindDialog Find.State
    | ParametersDialog
    | ShortcutsDialog
    | BattleDialog BattleVcr.State
    | QuestionDialog (Dialog.Question Msg)


{-| The planet as it was when the dialog opened, and what the player did since. `editor` is there while they change the
templates.
-}
type alias Producing =
    { planet : Planet
    , economy : Economy
    , state : Production.State
    , editor : Maybe Templates.Editor
    }


type Page
    = MapPage
    | ReportPage Report.Kind
    | ScoresPage
    | ResearchPage
    | TechnologiesPage
    | DesignerPage
    | RacePage


{-| `received` is what the server gave, and `turn` is the same with the orders of the draft. `shown` is this one without
what the settings hide. It is kept because the map is drawn again when it is another value. `waypoint` is the selected
one of the fleet that receives the orders, and `other` the one that the player chose at the same place.
-}
type alias Game =
    { received : Turn
    , draft : Draft
    , turn : Turn
    , shown : Turn
    , map : Map.Model
    , messages : Messages.State
    , writing : Letters.State
    , waypoint : Int
    , other : Maybe Object

    -- While the player drags in the gauge of the fuel, until the turn with the order is there
    , fueling : Maybe Cargo.State
    , templates : Templates
    }


type PlanetEdit
    = SetPlanetRoute (Maybe Turn.PlanetId)
    | SetPackets (Maybe Turn.PlanetId)
    | SetPacketTarget Turn.PacketTarget


type Msg
    = OpenTurn
    | GotAnswer RequestId (Result Bridge.Error Bridge.Answer)
    | GotInvalidAnswer String
    | MapMsg Map.Msg
    | Select Object
    | SelectAndReveal Object
    | SelectWaypoint Int
    | ChooseOther Object
    | ChangeTiles Tiles.Msg
    | Resized Float Float
    | Arrange Layout.Arrangement
    | SendTile Tiles.Tile Tiles.Panel
    | SendPane Layout.Pane Tiles.Panel
    | AcceptLayoutName
    | ChangeBorder Layout.Msg
    | GoTo Messages.Target
    | Follow Messages.Target
    | PointTo Object
    | Show Page
    | ChangeReport Report.Kind Table.Msg
    | ClickInReport Report.Click
    | ChangeScores Scores.State
    | DecideResearch Research.Decision
    | ChangeTechnologies Technologies.State
    | ShowTechnology String
    | ChangeDesigner Designer.Msg
    | GiveDesign Order
    | Ask (Dialog.Question Msg)
    | Answer Msg
    | MoveMessage Messages.Move
    | ShowAllMessages Bool
    | FilterMessages Turn.Message Bool
    | OpenLetters
    | Write Letters.Msg
    | SetSettings Settings
    | KeyPressed Keyboard.Action
    | Give Order
    | EditRoute Int Route.Edit
    | EditPlanet Turn.PlanetId PlanetEdit
    | SetMode MapMode
    | Undo
    | Review
    | CloseDialog
    | Submit
    | ChangeOrders
    | OpenProduction Planet
    | ChangeProduction Production.Msg
    | OpenTemplates
    | ChangeTemplates Slots.Msg
    | AcceptTemplates
    | CloseTemplates
    | OpenZipOrders (List Turn.TransportOrder)
    | ChangeZipOrders Slots.Msg
    | AcceptZipOrders
    | OpenCargo Turn.Fleet Object
    | OpenJettison Turn.Fleet
    | OpenGift Planet Turn.Fleet
    | ChangeCargo Cargo.Msg
    | PullFuel Turn.Fleet Turn.Fleet Int
    | GiveFuel
    | ChangeDiamond Diamond.Msg
    | ChooseInDiamond Msg
    | OpenShips Turn.Fleet (Maybe Turn.Fleet)
    | ChangeShips ShipTransfer.Msg
    | SplitAll Turn.Fleet
    | OpenMerge Turn.Fleet
    | ChangeMerge MergeFleets.Msg
    | OpenRename Turn.Fleet
    | ChangeName String
    | OpenBattlePlans (Maybe Int)
    | OpenRelations
    | Explain Explain.Shown
    | CloseExplanation
    | OpenFind
    | FromViewMenu ViewMenu.Action
    | FromToolbar Toolbar.Action
    | ChangeFind String
    | AcceptFind
    | ChangeBattlePlans BattlePlans.Msg
    | OpenBattle Turn.Battle
    | PlayBattle BattleVcr.Msg
    | AcceptDialog
    | AcceptProductionAndOpen Planet
    | CloseProblem
    | NoOp


subscriptions : Model -> Sub Msg
subscriptions model =
    Sub.batch
        [ Bridge.responses GotAnswer GotInvalidAnswer
        , Browser.Events.onResize (\width height -> Resized (toFloat width) (toFloat height))
        , Sub.map ChangeDesigner (Designer.subscriptions model.designer)
        , Sub.map ChangeDiamond (Diamond.subscriptions model.diamond)
        , if model.game == Nothing then
            Sub.none

          else
            Sub.batch
                [ model.game |> Maybe.map (.map >> Map.subscriptions (model.page == MapPage && model.dialog == NoDialog) >> Sub.map MapMsg) |> Maybe.withDefault Sub.none
                , if model.explained /= Nothing then
                    Dialog.escape CloseExplanation

                  else if model.dialog == NoDialog then
                    Sub.map KeyPressed (Keyboard.subscription { onMap = model.page == MapPage })

                  else
                    escape model.dialog |> Maybe.map Dialog.escape |> Maybe.withDefault Sub.none
                , case model.dialog of
                    BattleDialog state ->
                        Sub.map PlayBattle (BattleVcr.subscriptions state)

                    _ ->
                        Sub.none
                ]
        ]


{-| What Escape does.
-}
escape : Dialog -> Maybe Msg
escape dialog =
    case dialog of
        NoDialog ->
            Nothing

        ProductionDialog { editor } ->
            case editor of
                Just { slots } ->
                    if Slots.isNaming slots then
                        Just (ChangeTemplates Slots.CancelName)

                    else
                        Just CloseTemplates

                Nothing ->
                    Just CloseDialog

        ZipOrdersDialog { slots } ->
            if Slots.isNaming slots then
                Just (ChangeZipOrders Slots.CancelName)

            else
                Just CloseDialog

        BattlePlansDialog { step } ->
            if step == BattlePlans.Looking then
                Just (ChangeBattlePlans BattlePlans.Close)

            else
                Just (ChangeBattlePlans BattlePlans.Back)

        _ ->
            Just CloseDialog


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
                open turn draft model |> Tuple.mapSecond (\opening -> Cmd.batch [ opening, Bridge.ownKeys Keyboard.own ])

            else
                ( model, Cmd.none )

        GotAnswer id (Ok (Bridge.Previewed changes)) ->
            if id == model.previewing then
                settle { model | waiting = False, game = Maybe.map (\game -> setTurn model.settings (Turn.apply changes game.received) game) model.game }

            else
                ( model, Cmd.none )

        GotAnswer id (Ok (Bridge.Plotted route)) ->
            case model.plotting of
                Just plotting ->
                    if id == plotting.id then
                        giveRoute plotting.waypoint route { model | plotting = Nothing }

                    else
                        ( model, Cmd.none )

                Nothing ->
                    ( model, Cmd.none )

        GotAnswer id (Ok (Bridge.Drawn design)) ->
            if id == model.drawing then
                ( { model | designer = Designer.figured design model.designer }, Cmd.none )

            else
                ( model, Cmd.none )

        GotAnswer _ (Ok Bridge.Saved) ->
            ( model, Cmd.none )

        GotAnswer _ (Ok Bridge.Submitted) ->
            let
                ( sent, keeping ) =
                    keepDraft { model | submitting = Nothing, game = Maybe.map (\game -> { game | draft = Draft.submit game.draft }) model.game }
            in
            if model.generates then
                update OpenTurn sent |> Tuple.mapSecond (\opening -> Cmd.batch [ keeping, opening ])

            else
                ( sent, keeping )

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
                let
                    told =
                        { model | submitting = Nothing, problem = Just error.message }
                in
                if error.code == "submitted" then
                    keepDraft { told | game = Maybe.map (\game -> { game | draft = Draft.alreadySubmitted game.draft }) model.game }

                else
                    ( told, Cmd.none )

            else if id == model.previewing || Just id == Maybe.map .id model.plotting then
                ( { model | waiting = False, plotting = Nothing, queued = [], problem = Just error.message }, Cmd.none )

            else
                ( { model | problem = Just error.message }, Cmd.none )

        GotInvalidAnswer message ->
            ( { model | loading = False, problem = Just message }, Cmd.none )

        MapMsg mapMsg ->
            case model.game of
                Just game ->
                    let
                        ( map, cmd, event ) =
                            Map.update game.shown (movable model game) mapMsg game.map

                        ( moved, saving ) =
                            if Map.place map == Map.place game.map && Map.drawnCircles map == Map.drawnCircles game.map then
                                ( { model | game = Just (setMap map game) }, Cmd.none )

                            else
                                save { model | game = Just (setMap map game) }

                        ( done, doing ) =
                            event |> Maybe.map (\one -> onMap one moved) |> Maybe.withDefault ( moved, Cmd.none )
                    in
                    ( done, Cmd.batch [ saving, Cmd.map MapMsg cmd, doing ] )

                Nothing ->
                    ( model, Cmd.none )

        Select object ->
            ( { model | game = Maybe.map (\game -> setMap (Map.select game.turn object game.map) game) model.game }, Cmd.none )

        SelectWaypoint waypoint ->
            ( { model | game = Maybe.map (\game -> { game | waypoint = waypoint }) model.game }, Cmd.none )

        ChooseOther object ->
            ( { model | game = Maybe.map (\game -> { game | other = Just object }) model.game }, Cmd.none )

        ChangeTiles change ->
            let
                settings =
                    model.settings

                before =
                    arrangementOf model (Layout.tilesOf settings)

                { arrangement, drag, cmd } =
                    Tiles.update change before model.drag

                ( changed, saving ) =
                    if arrangement == before then
                        ( { model | drag = drag }, Cmd.none )

                    else
                        rearrange (setArrangement model arrangement settings) { model | drag = drag }
            in
            ( changed, Cmd.batch [ saving, Cmd.map ChangeTiles cmd ] )

        -- Without a chosen layout, the window gives one
        Resized width height ->
            update (MapMsg Map.measureAgain) { model | window = { width = width, height = height } }

        Arrange layout ->
            let
                settings =
                    model.settings
            in
            rearrange { settings | layout = layout } model

        SendTile tile panel ->
            rearrange (setArrangement model (arrangementOf model (Layout.tilesOf model.settings) |> Tiles.send panel tile) model.settings) model

        SendPane pane panel ->
            update (Arrange (Layout.send (Layout.now model.window model.settings.layout) pane panel model.settings.layout)) model

        AcceptLayoutName ->
            case model.dialog of
                SaveLayoutDialog name ->
                    rearrange (Layout.save (Layout.now model.window model.settings.layout) (String.trim name) model.settings) { model | dialog = NoDialog }

                _ ->
                    ( model, Cmd.none )

        ChangeBorder change ->
            let
                settings =
                    model.settings

                { arrangement, drag, cmd, isDone } =
                    Layout.update panesId (Layout.now model.window settings.layout) change settings model.border

                changed =
                    { model | border = drag, settings = { settings | layout = arrangement } }

                -- The map is only drawn again at the end
                ( done, doing ) =
                    if isDone then
                        update (Arrange arrangement) changed

                    else
                        ( changed, Cmd.none )
            in
            ( done, Cmd.batch [ doing, Cmd.map ChangeBorder cmd ] )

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

        GoTo Messages.DesignsDialog ->
            update (Show DesignerPage) model

        GoTo Messages.RelationsDialog ->
            update OpenRelations model

        GoTo (Messages.Browser name) ->
            update (ShowTechnology name) model

        GoTo (Messages.Production planet) ->
            case model.game |> Maybe.andThen (\game -> ifOrders model game (OpenProduction planet)) of
                Just opening ->
                    update opening model

                Nothing ->
                    ( model, Cmd.none )

        GoTo (Messages.Recording battle) ->
            update (OpenBattle battle) model

        -- As in the original, the player sees where to look
        Follow target ->
            let
                followed =
                    { model | game = Maybe.map (\game -> { game | messages = Messages.followed game.messages }) model.game }
            in
            case target of
                Messages.OnMap object ->
                    update (PointTo object) followed

                _ ->
                    update (GoTo target) followed

        PointTo object ->
            let
                ( selected, selecting ) =
                    update (Select object) { model | page = MapPage }
            in
            update (MapMsg Map.goTo) selected |> Tuple.mapSecond (\showing -> Cmd.batch [ selecting, showing ])

        Show page ->
            ( { model | page = page }, Cmd.none )

        ChangeReport kind change ->
            let
                settings =
                    model.settings

                { state, menu, cmd } =
                    Report.update kind change settings.reports model.columnMenu

                ( changed, saving ) =
                    if state == settings.reports then
                        ( { model | columnMenu = menu }, Cmd.none )

                    else
                        save { model | columnMenu = menu, settings = { settings | reports = state } }
            in
            ( changed, Cmd.batch [ saving, Cmd.map (ChangeReport kind) cmd ] )

        ClickInReport click ->
            case ( click, model.game ) of
                ( Report.Explained shown, _ ) ->
                    update (Explain shown) model

                ( Report.ChangeProduction planet, Just game ) ->
                    ifOrders model game (OpenProduction planet) |> Maybe.map (\opening -> update opening model) |> Maybe.withDefault ( model, Cmd.none )

                ( Report.ChangeCargo fleet, Just game ) ->
                    ifOrders model game () |> Maybe.andThen (\_ -> openingHold game.turn fleet) |> Maybe.map (\opening -> update opening model) |> Maybe.withDefault ( model, Cmd.none )

                ( Report.ShowNext fleet, _ ) ->
                    let
                        ( shown, showing ) =
                            update (SelectAndReveal (Object.Fleet fleet)) model

                        ( selected, selecting ) =
                            update (SelectWaypoint 1) shown
                    in
                    ( selected, Cmd.batch [ showing, selecting ] )

                _ ->
                    ( model, Cmd.none )

        ChangeScores scores ->
            ( { model | scores = scores }, Cmd.none )

        DecideResearch decision ->
            if model.waiting || model.plotting /= Nothing then
                ( { model | queued = model.queued ++ [ msg ] }, Cmd.none )

            else
                case model.game of
                    Just { turn } ->
                        give [ Order.ChangeResearch (Research.decide decision turn.research) ] model

                    Nothing ->
                        settle model

        ChangeTechnologies technologies ->
            ( { model | technologies = technologies }, Cmd.none )

        ShowTechnology name ->
            ( { model | technologies = Technologies.only name, page = TechnologiesPage }, Cmd.none )

        ChangeDesigner change ->
            case model.game of
                Just { turn } ->
                    let
                        designer =
                            Designer.update turn change model.designer

                        id =
                            Bridge.next model.lastRequest

                        changed =
                            { model | designer = designer }
                    in
                    case ( Designer.sketch turn designer == Designer.sketch turn model.designer, Designer.sketch turn designer ) of
                        ( False, Just plan ) ->
                            ( { changed | lastRequest = id, drawing = id }, Bridge.draw id plan )

                        _ ->
                            ( changed, Cmd.none )

                Nothing ->
                    ( model, Cmd.none )

        GiveDesign order ->
            give [ order ] { model | designer = Designer.accepted order model.designer }

        Ask question ->
            ( { model | dialog = QuestionDialog question }, focusDialog )

        Answer yes ->
            update yes { model | dialog = NoDialog }

        MoveMessage direction ->
            ( { model | game = Maybe.map (\game -> { game | messages = Messages.move game.turn.messages direction game.messages }) model.game }, Cmd.none )

        ShowAllMessages all ->
            ( { model | game = Maybe.map (\game -> { game | messages = Messages.showAll game.turn.messages all game.messages }) model.game }, Cmd.none )

        FilterMessages message filtered ->
            save { model | game = Maybe.map (\game -> { game | messages = Messages.filter message filtered game.messages }) model.game }

        OpenLetters ->
            case model.game of
                Just game ->
                    if canWrite model game then
                        ( { model | game = Just { game | writing = Letters.open (Draft.letters game.draft) (Messages.replyTo game.turn.messages game.messages) game.writing } }
                        , Browser.Dom.focus "letter" |> Task.attempt (always NoOp)
                        )

                    else
                        ( model, Cmd.none )

                Nothing ->
                    ( model, Cmd.none )

        Write change ->
            case model.game of
                Just game ->
                    let
                        ( writing, orders ) =
                            Letters.update { letters = Draft.letters game.draft, longest = game.turn.diplomacy.longestMessage } change game.writing

                        changed =
                            { model | game = Just { game | writing = writing } }
                    in
                    if List.isEmpty orders then
                        ( changed, Cmd.none )

                    else
                        give orders changed

                Nothing ->
                    ( model, Cmd.none )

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

        EditRoute number change ->
            if model.waiting || model.plotting /= Nothing then
                ( { model | queued = model.queued ++ [ msg ] }, Cmd.none )

            else
                editRoute number change model

        EditPlanet id change ->
            if model.waiting || model.plotting /= Nothing then
                ( { model | queued = model.queued ++ [ msg ] }, Cmd.none )

            else
                editPlanet id change model

        SetMode mode ->
            ( { model | mode = mode }, Cmd.none )

        Undo ->
            changeDraft Draft.undo model |> Tuple.mapFirst reopenLetter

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
                        ( { model | lastRequest = id, submitting = Just id, problem = Nothing }, Bridge.submit id { replace = Draft.replaces draft } (Draft.orders draft) )

                    else
                        ( model, Cmd.none )

                Nothing ->
                    ( model, Cmd.none )

        ChangeOrders ->
            keepDraft { model | problem = Nothing, game = Maybe.map (\game -> { game | draft = Draft.reopen game.draft }) model.game }

        OpenProduction { id } ->
            case model.game |> Maybe.andThen (.turn >> Turn.planetWith id) |> Maybe.andThen (\planet -> planet.economy |> Maybe.map (Tuple.pair planet)) of
                Just ( planet, economy ) ->
                    ( { model | dialog = ProductionDialog { planet = planet, economy = economy, state = Production.init economy, editor = Nothing } }, focusDialog )

                Nothing ->
                    ( model, Cmd.none )

        ChangeProduction change ->
            case model.dialog of
                ProductionDialog producing ->
                    preview { model | dialog = ProductionDialog { producing | state = Production.update producing.economy.products change producing.state } }

                _ ->
                    ( model, Cmd.none )

        OpenTemplates ->
            changeEditor (\_ -> model.game |> Maybe.map (\{ turn, templates } -> Templates.edit turn.colonies templates)) model

        ChangeTemplates change ->
            changeEditor (\{ editor, state } -> Maybe.map (Templates.update state change) editor) model

        AcceptTemplates ->
            case ( model.dialog, model.game ) of
                ( ProductionDialog producing, Just game ) ->
                    let
                        ( templates, orders ) =
                            producing.editor |> Maybe.map (Templates.order game.turn.colonies) |> Maybe.withDefault ( game.templates, [] )

                        ( saved, saving ) =
                            save { model | dialog = ProductionDialog { producing | editor = Nothing }, game = Just { game | templates = templates } }
                    in
                    give orders saved |> Tuple.mapSecond (\giving -> Cmd.batch [ saving, giving, focusDialog ])

                _ ->
                    ( model, Cmd.none )

        CloseTemplates ->
            changeEditor (\_ -> Nothing) model

        OpenZipOrders orders ->
            ( { model | dialog = ZipOrdersDialog (ZipOrders.edit orders model.settings.zipOrders) }, focusDialog )

        ChangeZipOrders change ->
            case model.dialog of
                ZipOrdersDialog editor ->
                    let
                        changed =
                            ZipOrders.update change editor
                    in
                    ( { model | dialog = ZipOrdersDialog changed }
                    , if Slots.isNaming changed.slots == Slots.isNaming editor.slots then
                        Cmd.none

                      else
                        focusDialog
                    )

                _ ->
                    ( model, Cmd.none )

        AcceptZipOrders ->
            case model.dialog of
                ZipOrdersDialog editor ->
                    let
                        settings =
                            model.settings
                    in
                    update (SetSettings { settings | zipOrders = ZipOrders.accept editor }) { model | dialog = NoDialog }

                _ ->
                    ( model, Cmd.none )

        OpenCargo fleet object ->
            openFleetDialog msg fleet (\turn present -> Object.refresh turn object |> Maybe.andThen (Cargo.init turn present) |> Maybe.map CargoDialog) model

        OpenJettison fleet ->
            openFleetDialog msg fleet (\turn present -> Cargo.jettison turn present |> Maybe.map CargoDialog) model

        OpenGift planet fleet ->
            openFleetDialog msg fleet (\turn present -> Turn.planetWith planet.id turn |> Maybe.andThen (\now -> Cargo.ofPlanet turn now present) |> Maybe.map CargoDialog) model

        ChangeCargo change ->
            case model.dialog of
                CargoDialog state ->
                    ( { model | dialog = CargoDialog (Cargo.update change state) }, Cmd.none )

                _ ->
                    ( model, Cmd.none )

        PullFuel fleet other amount ->
            if model.waiting || model.plotting /= Nothing then
                ( model, Cmd.none )

            else
                ( { model | game = model.game |> Maybe.map (\game -> { game | fueling = Cargo.pullFuel game.turn fleet other amount game.fueling }) }, Cmd.none )

        GiveFuel ->
            case model.game |> Maybe.andThen .fueling |> Maybe.map Cargo.orders of
                Just (order :: more) ->
                    if model.waiting || model.plotting /= Nothing then
                        ( model, Cmd.none )

                    else
                        give (order :: more) model

                _ ->
                    ( { model | game = model.game |> Maybe.map (\game -> { game | fueling = Nothing }) }, Cmd.none )

        ChangeDiamond change ->
            Diamond.update change model.diamond |> Tuple.mapBoth (\diamond -> { model | diamond = diamond }) (Cmd.map ChangeDiamond)

        ChooseInDiamond chosen ->
            update chosen { model | diamond = Diamond.init }

        OpenShips fleet other ->
            openFleetDialog msg
                fleet
                (\turn present ->
                    case other of
                        Just { owner, number } ->
                            Turn.fleetWith { owner = owner, number = number } turn |> Maybe.map (Just >> ShipTransfer.init turn present >> ShipsDialog)

                        Nothing ->
                            Just (ShipsDialog (ShipTransfer.init turn present Nothing))
                )
                model

        ChangeShips change ->
            case model.dialog of
                ShipsDialog state ->
                    ( { model | dialog = ShipsDialog (ShipTransfer.update change state) }, Cmd.none )

                _ ->
                    ( model, Cmd.none )

        SplitAll { number } ->
            if model.waiting || model.plotting /= Nothing then
                ( { model | queued = model.queued ++ [ msg ] }, Cmd.none )

            else
                give (model.game |> Maybe.andThen (\{ turn } -> Turn.fleetWith { owner = turn.player, number = number } turn |> Maybe.map (ShipTransfer.splitAll turn)) |> Maybe.withDefault []) model

        OpenMerge fleet ->
            openFleetDialog msg fleet (\turn present -> MergeFleets.init turn present |> Maybe.map MergeDialog) model

        ChangeMerge change ->
            case model.dialog of
                MergeDialog state ->
                    ( { model | dialog = MergeDialog (MergeFleets.update change state) }, Cmd.none )

                _ ->
                    ( model, Cmd.none )

        OpenRename fleet ->
            openFleetDialog msg fleet (\_ { number, name } -> Just (RenameDialog { fleet = number, before = name, name = name })) model

        ChangeName name ->
            case model.dialog of
                RenameDialog renaming ->
                    ( { model | dialog = RenameDialog { renaming | name = name } }, Cmd.none )

                SaveLayoutDialog _ ->
                    ( { model | dialog = SaveLayoutDialog name }, Cmd.none )

                _ ->
                    ( model, Cmd.none )

        -- With the plan of the fleet that receives the orders, like the original. The fleet is given when it asks for a plan.
        OpenBattlePlans fleet ->
            let
                plan =
                    model.game |> Maybe.andThen commandedFleet |> Maybe.andThen .orders |> Maybe.map .battlePlan |> Maybe.withDefault 0
            in
            ( { model | dialog = BattlePlansDialog (fleet |> Maybe.map (\number -> BattlePlans.forFleet { fleet = number, plan = plan }) |> Maybe.withDefault (BattlePlans.init plan)) }, focusDialog )

        -- Not without other humans, like the original
        OpenRelations ->
            if relationsAreFixed model then
                ( model, Cmd.none )

            else
                ( { model | dialog = RelationsDialog }, focusDialog )

        Explain shown ->
            ( { model | explained = Just shown }, Browser.Dom.focus "explanation" |> Task.attempt (always NoOp) )

        CloseExplanation ->
            ( { model | explained = Nothing }, Cmd.none )

        FromToolbar (Toolbar.Change settings) ->
            update (SetSettings settings) model

        FromToolbar Toolbar.Find ->
            update OpenFind model

        FromViewMenu action ->
            let
                settings =
                    model.settings
            in
            case action of
                ViewMenu.Arrange arrangement ->
                    update (Arrange arrangement) model

                ViewMenu.ChooseLayout layout ->
                    rearrange (Layout.choose layout settings) model

                ViewMenu.OpenLayout saved ->
                    update (Arrange (Layout.open saved settings.layout)) model

                ViewMenu.DeleteLayout name ->
                    update (Arrange (Layout.delete name settings.layout)) model

                ViewMenu.SaveLayout ->
                    ( { model | dialog = SaveLayoutDialog (settings.layout.custom |> Maybe.map .name |> Maybe.withDefault "") }, focusDialog )

                ViewMenu.ColorPlayers wanted ->
                    save { model | settings = { settings | playerColors = wanted } }

                ViewMenu.Zoom percent ->
                    update (MapMsg (Map.zoomTo percent)) { model | page = MapPage }

                ViewMenu.ShowParameters ->
                    ( { model | dialog = ParametersDialog }, focusDialog )

                ViewMenu.Print ->
                    ( model, Bridge.print () )

                ViewMenu.DumpToFile kind ->
                    ( model
                    , case model.game of
                        Just { turn } ->
                            let
                                { name, content } =
                                    Dump.file turn kind
                            in
                            File.Download.string name "text/tab-separated-values" content

                        Nothing ->
                            Cmd.none
                    )

                ViewMenu.ShowShortcuts ->
                    ( { model | dialog = ShortcutsDialog }, focusDialog )

        CloseProblem ->
            ( { model | problem = Nothing }, Cmd.none )

        OpenFind ->
            ( { model | dialog = FindDialog Find.init }, Browser.Dom.focus "find" |> Task.attempt (always NoOp) )

        ChangeFind name ->
            ( { model | dialog = FindDialog { name = name, failed = False } }, Cmd.none )

        AcceptFind ->
            case ( model.dialog, model.game ) of
                ( FindDialog { name }, Just { turn } ) ->
                    case Find.search turn name of
                        Just object ->
                            update (SelectAndReveal object) { model | dialog = NoDialog } |> Tuple.first |> update (MapMsg Map.locate)

                        Nothing ->
                            ( { model | dialog = FindDialog { name = name, failed = True } }, Browser.Dom.focus "find" |> Task.attempt (always NoOp) )

                _ ->
                    ( model, Cmd.none )

        OpenBattle battle ->
            ( { model | dialog = BattleDialog (BattleVcr.init model.settings.battleSpeed battle) }, focusDialog )

        PlayBattle change ->
            case model.dialog of
                BattleDialog before ->
                    let
                        state =
                            BattleVcr.update change before

                        settings =
                            model.settings

                        changed =
                            { model | dialog = BattleDialog state }
                    in
                    if state.speed == settings.battleSpeed then
                        ( changed, Cmd.none )

                    else
                        save { changed | settings = { settings | battleSpeed = state.speed } }

                _ ->
                    ( model, Cmd.none )

        ChangeBattlePlans change ->
            case ( model.dialog, model.game ) of
                ( BattlePlansDialog state, Just { turn } ) ->
                    if model.waiting || model.plotting /= Nothing then
                        ( { model | queued = model.queued ++ [ msg ] }, Cmd.none )

                    else
                        let
                            ( changed, orders ) =
                                BattlePlans.update turn change state

                            shown =
                                { model
                                    | dialog =
                                        if change == BattlePlans.Close then
                                            NoDialog

                                        else
                                            BattlePlansDialog changed
                                }

                            focus =
                                if changed.step == BattlePlans.Looking && state.step == BattlePlans.Looking || isTyping change then
                                    Cmd.none

                                else
                                    focusDialog

                            isTyping one =
                                case one of
                                    BattlePlans.ChangeName _ ->
                                        True

                                    _ ->
                                        False
                        in
                        (if List.isEmpty orders then
                            settle shown

                         else
                            give orders shown
                        )
                            |> Tuple.mapSecond (\cmd -> Cmd.batch [ cmd, focus ])

                _ ->
                    settle model

        AcceptDialog ->
            give (ordersOfDialog model.dialog) { model | dialog = NoDialog }

        AcceptProductionAndOpen planet ->
            let
                ( accepted, cmd ) =
                    update AcceptDialog model

                ( opened, focus ) =
                    update (Select (Object.Planet planet)) accepted |> Tuple.first |> update (OpenProduction planet)
            in
            ( opened, Cmd.batch [ cmd, focus ] )

        NoOp ->
            ( model, Cmd.none )


open : Turn -> Result String Draft -> Model -> ( Model, Cmd Msg )
open turn saved model =
    let
        { settings, place, filters, templates, circles } =
            Settings.Storage.open turn model.saved

        ( map, cmd ) =
            Map.init turn place circles

        game =
            { received = turn
            , draft = Result.withDefault Draft.empty saved
            , turn = turn
            , shown = Settings.shown settings turn
            , map = map
            , messages = Messages.init filters turn.messages
            , writing = Letters.init
            , waypoint = 0
            , other = Nothing
            , fueling = Nothing
            , templates = templates
            }

        ( opened, previewing ) =
            preview
                { model
                    | loading = False
                    , settings = settings
                    , dialog = NoDialog
                    , submitting = Nothing
                    , plotting = Nothing
                    , queued = []
                    , mode = MapMode.Select
                    , designer = Designer.init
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
    let
        map =
            Map.refresh turn game.map
    in
    { game
        | turn = turn
        , fueling = Nothing
        , shown = Settings.shown settings turn
        , map = map
        , waypoint = min game.waypoint (commandedFleet { turn = turn, map = map } |> Maybe.map (.route >> List.length) |> Maybe.withDefault 0)
    }


{-| The fleet of the player that receives the orders.
-}
commandedFleet : { a | turn : Turn, map : Map.Model } -> Maybe Turn.Fleet
commandedFleet { turn, map } =
    case Map.commanded map of
        Just (Object.Fleet { owner, number }) ->
            Turn.fleetWith { owner = owner, number = number } turn

        _ ->
            Nothing


{-| The tiles of a planet and those of a fleet are arranged apart.
-}
arrangementOf : Model -> Tiles.Arrangements -> Tiles.Arrangement
arrangementOf model { planet, fleet } =
    if isFleetCommanded model then
        fleet

    else
        planet


setArrangement : Model -> Tiles.Arrangement -> Settings -> Settings
setArrangement model arrangement settings =
    let
        tiles =
            Layout.tilesOf settings
    in
    Layout.setTiles
        (if isFleetCommanded model then
            { tiles | fleet = arrangement }

         else
            { tiles | planet = arrangement }
        )
        settings


{-| The map can have another size then.
-}
rearrange : Settings -> Model -> ( Model, Cmd Msg )
rearrange settings model =
    let
        ( saved, saving ) =
            save { model | settings = settings }
    in
    update (MapMsg Map.measureAgain) saved |> Tuple.mapSecond (\measuring -> Cmd.batch [ saving, measuring ])


isFleetCommanded : Model -> Bool
isFleetCommanded { game } =
    game |> Maybe.andThen (.map >> Map.commanded) |> Maybe.map Object.isFleet |> Maybe.withDefault False


panesId : String
panesId =
    "panes"


focusDialog : Cmd Msg
focusDialog =
    Browser.Dom.focus "dialog" |> Task.attempt (always NoOp)



-- WAYPOINTS


{-| What a click on the cargo of a fleet opens. Nothing for a fleet that carries nothing, and in deep space where there are
already minerals.
-}
openingHold : Turn -> Turn.Fleet -> Maybe Msg
openingHold turn fleet =
    let
        carries =
            (fleet.orders |> Maybe.map .cargoCapacity |> Maybe.withDefault 0) > 0
    in
    case ( carries, Turn.planetAt fleet.position turn ) of
        ( True, Just planet ) ->
            Just (OpenCargo fleet (Object.Planet planet))

        ( True, Nothing ) ->
            if List.any Object.isMinerals (Object.at fleet.position turn) then
                Nothing

            else
                Just (OpenJettison fleet)

        ( False, _ ) ->
            Nothing


{-| The route that the player can change on the map.
-}
movable : Model -> Game -> List Turn.Point
movable model game =
    commandedFleet game |> Maybe.andThen (ifOrders model game) |> Maybe.map Route.stops |> Maybe.withDefault []


onMap : Map.Event -> Model -> ( Model, Cmd Msg )
onMap event model =
    case ( event, model.game ) of
        ( Map.Clicked click, Just game ) ->
            case Map.commanded game.map |> Maybe.andThen (ifOrders model game) |> Maybe.andThen (orderOfClick model.mode click) of
                Just msg ->
                    let
                        ( done, cmd ) =
                            update msg model
                    in
                    ( { done
                        | mode =
                            if model.mode == MapMode.AddWaypoints then
                                model.mode

                            else
                                MapMode.Select
                      }
                    , cmd
                    )

                Nothing ->
                    -- A click next to the planets does not end their modes
                    if List.member model.mode [ MapMode.ChooseDestination, MapMode.ChooseRoute ] then
                        ( model, Cmd.none )

                    else
                        ( { model | game = Just (selectOnMap click game) }, Cmd.none )

        ( Map.DroppedWaypoint waypoint click, Just game ) ->
            case commandedFleet game of
                Just fleet ->
                    if (Route.stops fleet |> List.drop waypoint |> List.head) == Just (clickedTarget fleet click).position then
                        ( model, Cmd.none )

                    else
                        update (EditRoute fleet.number (Route.Move waypoint (clickedTarget fleet click))) model

                Nothing ->
                    ( model, Cmd.none )

        ( _, Nothing ) ->
            ( model, Cmd.none )


{-| Nothing when the click only selects.
-}
orderOfClick : MapMode -> Map.Click -> Object -> Maybe Msg
orderOfClick mode ({ keys } as click) commanded =
    case commanded of
        Object.Fleet fleet ->
            if mode == MapMode.AddWaypoints || keys.shift || keys.alt then
                Just (EditRoute fleet.number (Route.Add { to = clickedTarget fleet click, hurry = keys.alt }))

            else
                Nothing

        Object.Planet planet ->
            let
                driver =
                    planet.economy |> Maybe.andThen .starbase |> Maybe.map .driver |> Maybe.withDefault 0

                -- The planet itself is for none
                other clicked =
                    if clicked.id == planet.id then
                        Nothing

                    else
                        Just clicked.id
            in
            if driver > 0 && (mode == MapMode.ChooseDestination || (mode == MapMode.Select && keys.shift)) then
                Maybe.map (other >> SetPackets >> EditPlanet planet.id) click.planet

            else if mode == MapMode.ChooseRoute || (mode == MapMode.Select && keys.ctrl) then
                Maybe.map (other >> SetPlanetRoute >> EditPlanet planet.id) click.planet

            else
                Nothing

        _ ->
            Nothing


editPlanet : Turn.PlanetId -> PlanetEdit -> Model -> ( Model, Cmd Msg )
editPlanet id change model =
    let
        order economy =
            let
                settings =
                    { planet = id, researchGetsLeftovers = economy.researchGetsLeftovers, route = economy.route, packets = economy.packets }
            in
            case change of
                SetPlanetRoute route ->
                    { settings | route = route }

                SetPackets destination ->
                    { settings | packets = Maybe.map (\planet -> { planet = planet, warp = economy.packets |> Maybe.map .warp |> Maybe.withDefault (safeWarp economy) }) destination }

                SetPacketTarget target ->
                    { settings | packets = Just target }

        -- As the original does for a new starbase: two drivers throw 1 warp faster
        safeWarp { starbase } =
            case starbase of
                Just { driver, drivers } ->
                    if drivers then
                        driver + 1

                    else
                        driver

                Nothing ->
                    5
    in
    case model.game |> Maybe.andThen (\game -> Turn.planetWith id game.turn |> Maybe.andThen .economy |> Maybe.andThen (ifOrders model game)) of
        Just economy ->
            give [ Order.ChangeSettings (order economy) ] model

        Nothing ->
            settle model


{-| The nearest object, or else a place in space. A fleet does not follow itself.
-}
clickedTarget : Turn.Fleet -> Map.Click -> Turn.Target
clickedTarget fleet { place, objects } =
    let
        space position =
            { kind = Turn.ToSpace, owner = 0, number = 0, position = position }
    in
    case objects |> List.map Route.targetOf |> List.filter ((/=) (Route.targetOf (Object.Fleet fleet))) of
        target :: _ ->
            target

        [] ->
            space (objects |> List.head |> Maybe.map Object.position |> Maybe.withDefault place)


{-| A click on a waypoint of the fleet that receives the orders selects it too.
-}
selectOnMap : Map.Click -> Game -> Game
selectOnMap click game =
    let
        clicked =
            setMap (Map.click game.shown click.objects game.map) game

        isHere place =
            case click.objects of
                object :: _ ->
                    Object.position object == place

                [] ->
                    click.isNear place

        waypoint =
            commandedFleet clicked
                |> Maybe.map Route.stops
                |> Maybe.withDefault []
                |> List.indexedMap Tuple.pair
                |> List.filter (Tuple.second >> isHere)
                |> List.head
    in
    if Map.commanded clicked.map == Map.commanded game.map then
        { clicked | waypoint = waypoint |> Maybe.map Tuple.first |> Maybe.withDefault clicked.waypoint }

    else
        clicked


{-| When the engine must choose the warp of a leg, the order is given after its answer.
-}
editRoute : Int -> Route.Edit -> Model -> ( Model, Cmd Msg )
editRoute number change model =
    let
        outcome =
            model.game
                |> Maybe.andThen
                    (\game ->
                        Turn.fleetWith { owner = game.turn.player, number = number } game.turn
                            |> Maybe.andThen (ifOrders model game)
                            |> Maybe.andThen (Route.edit game.turn game.waypoint change)
                            |> Maybe.map (Tuple.pair game)
                    )
    in
    case outcome of
        Just ( game, { route, plot, waypoint } ) ->
            case plot of
                Just leg ->
                    let
                        id =
                            Bridge.next model.lastRequest
                    in
                    ( { model | lastRequest = id, plotting = Just { id = id, waypoint = waypoint } }, Bridge.plot id (Draft.orders game.draft) route leg )

                Nothing ->
                    giveRoute waypoint route model

        Nothing ->
            settle model


giveRoute : Int -> Order.RouteOrder -> Model -> ( Model, Cmd Msg )
giveRoute waypoint route model =
    give [ Order.ChangeRoute route ] { model | game = Maybe.map (\game -> { game | waypoint = waypoint }) model.game }


{-| Does what the player asked while the engine was busy.
-}
settle : Model -> ( Model, Cmd Msg )
settle model =
    case ( model.waiting || model.plotting /= Nothing, model.queued ) of
        ( False, msg :: others ) ->
            update msg { model | queued = others }

        _ ->
            ( model, Cmd.none )



-- ORDERS


relationsAreFixed : Model -> Bool
relationsAreFixed { game } =
    game |> Maybe.map (.turn >> .diplomacy >> .fixed) |> Maybe.withDefault True


{-| Not without other humans, like the original.
-}
canWrite : Model -> Game -> Bool
canWrite model { draft, turn } =
    canOrder model draft && turn.diplomacy.longestMessage > 0


isWriting : Model -> Bool
isWriting model =
    model.game |> Maybe.map (\game -> game.writing.isOpen && canWrite model game) |> Maybe.withDefault False


{-| What the orders have of the message on the screen, after they changed.
-}
reopenLetter : Model -> Model
reopenLetter model =
    let
        reopen ({ draft, writing } as game) =
            { game | writing = { writing | letter = Letters.saved (Draft.letters draft) writing.letter } }
    in
    { model | game = Maybe.map reopen model.game }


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
        ProductionDialog _ ->
            ordersOfDialog model.dialog

        _ ->
            []


{-| What the player asks with OK.
-}
ordersOfDialog : Dialog -> List Order
ordersOfDialog dialog =
    case dialog of
        ProductionDialog { planet, economy, state } ->
            Production.orders planet economy state

        CargoDialog state ->
            Cargo.orders state

        ShipsDialog state ->
            ShipTransfer.orders state |> Maybe.withDefault []

        MergeDialog state ->
            MergeFleets.orders state

        RenameDialog { fleet, before, name } ->
            if String.trim name == before then
                []

            else
                [ Order.RenameFleet { fleet = fleet, name = String.trim name } ]

        _ ->
            []


{-| Another window in the place of the dialog: the keys go to it.
-}
changeEditor : (Producing -> Maybe Templates.Editor) -> Model -> ( Model, Cmd Msg )
changeEditor toEditor model =
    case model.dialog of
        ProductionDialog producing ->
            let
                editor =
                    toEditor producing

                window =
                    Maybe.map (.slots >> Slots.isNaming)
            in
            ( { model | dialog = ProductionDialog { producing | editor = editor } }
            , if window editor == window producing.editor then
                Cmd.none

              else
                focusDialog
            )

        _ ->
            ( model, Cmd.none )


{-| Its dialog needs the turn with the last orders.
-}
openFleetDialog : Msg -> Turn.Fleet -> (Turn -> Turn.Fleet -> Maybe Dialog) -> Model -> ( Model, Cmd Msg )
openFleetDialog msg { owner, number } toDialog model =
    if model.waiting || model.plotting /= Nothing then
        ( { model | queued = model.queued ++ [ msg ] }, Cmd.none )

    else
        case model.game |> Maybe.andThen (\{ turn } -> Turn.fleetWith { owner = owner, number = number } turn |> Maybe.andThen (toDialog turn)) of
            Just dialog ->
                ( { model | dialog = dialog }, focusDialog )

            Nothing ->
                settle model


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
                settle
                    { asked
                        | waiting = False
                        , game =
                            if game.turn == game.received then
                                Just game

                            else
                                Just (setTurn model.settings game.received game)
                    }

            else
                ( { asked | waiting = True }, Bridge.preview id orders )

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
        Just { turn, map, messages, templates } ->
            let
                saved =
                    Settings.Storage.remember turn { settings = model.settings, place = Map.place map, filters = messages.filters, templates = templates, circles = Map.drawnCircles map } model.saved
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
            if isWriting model then
                case direction of
                    Messages.Previous ->
                        update (Write Letters.Previous) model

                    Messages.Next ->
                        update (Write Letters.Next) model

                    _ ->
                        ( model, Cmd.none )

            else
                update (MoveMessage direction) model

        Keyboard.GotoMessage ->
            if isWriting model then
                update (Write Letters.Done) model

            else
                case model.game |> Maybe.andThen (\{ turn, messages } -> Messages.current turn.messages messages |> Maybe.map (\message -> ( message.from, Messages.target turn messages message ))) of
                    Just ( Just _, _ ) ->
                        update OpenLetters model

                    Just ( Nothing, Just target ) ->
                        update (Follow target) model

                    _ ->
                        ( model, Cmd.none )

        Keyboard.DeleteWaypoint next ->
            if Maybe.map (.map >> Map.hasChosenCircle) model.game == Just True then
                update (MapMsg Map.deleteCircle) model

            else
                case model.game |> Maybe.andThen commandedFleet of
                    Just { number } ->
                        update (EditRoute number (Route.Delete next)) model

                    Nothing ->
                        ( model, Cmd.none )

        Keyboard.OpenDesigner ->
            update (Show DesignerPage) model

        Keyboard.OpenBattlePlans ->
            update (OpenBattlePlans Nothing) model

        Keyboard.OpenRelations ->
            update OpenRelations model

        Keyboard.OpenFind ->
            update OpenFind model

        Keyboard.OpenShortcuts ->
            update (FromViewMenu ViewMenu.ShowShortcuts) model

        Keyboard.OpenTechnologies ->
            update (Show TechnologiesPage) model

        Keyboard.OpenNextReport ->
            update
                (Show
                    (ReportPage
                        (Report.following
                            (case model.page of
                                ReportPage kind ->
                                    Just kind

                                _ ->
                                    Nothing
                            )
                        )
                    )
                )
                model

        Keyboard.OpenResearch ->
            update (Show ResearchPage) model

        Keyboard.OpenRace ->
            update (Show RacePage) model

        Keyboard.Generate ->
            if model.generates then
                update Submit model

            else
                ( model, Cmd.none )

        Keyboard.OpenScores ->
            update (Show ScoresPage) model

        Keyboard.Rename ->
            case model.game |> Maybe.andThen (\game -> commandedFleet game |> Maybe.andThen (ifOrders model game)) of
                Just fleet ->
                    update (OpenRename fleet) model

                Nothing ->
                    ( model, Cmd.none )

        Keyboard.ChangeProduction ->
            case model.game |> Maybe.andThen (\game -> Map.commanded game.map |> Maybe.andThen (ifOrders model game)) of
                Just (Object.Planet planet) ->
                    update (OpenProduction planet) model

                _ ->
                    ( model, Cmd.none )

        Keyboard.Step { next, starbase } ->
            let
                around game object =
                    case ( starbase, object ) of
                        ( True, Object.Planet _ ) ->
                            Report.starbases game.turn object

                        _ ->
                            Report.neighbours model.settings.zipOrders game.turn model.settings.reports object
            in
            goBeside next (model.game |> Maybe.andThen (\game -> Map.commanded game.map |> Maybe.map (around game))) model

        Keyboard.StepOthersFleet { next } ->
            goBeside next (model.game |> Maybe.map (\game -> Report.othersAround game.turn model.settings.reports (Map.selected game.map))) model

        Keyboard.StepWarp by ->
            case model.game |> Maybe.andThen commandedFleet of
                Just { number } ->
                    update (EditRoute number (Route.StepWarp by)) model

                Nothing ->
                    ( model, Cmd.none )

        Keyboard.SelectFirst ->
            case model.game |> Maybe.andThen (\{ turn, map } -> Object.first (Map.selected map) turn) of
                Just object ->
                    update (Select object) model |> Tuple.first |> update (MapMsg Map.reveal)

                Nothing ->
                    ( model, Cmd.none )


goBeside : Bool -> Maybe ( Maybe Object, Maybe Object ) -> Model -> ( Model, Cmd Msg )
goBeside next around model =
    case
        around
            |> Maybe.andThen
                (if next then
                    Tuple.second

                 else
                    Tuple.first
                )
    of
        Just object ->
            update (SelectAndReveal object) model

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
                nav [ class "join max-md:order-last max-w-full overflow-x-auto" ] [ viewTab model.page MapPage "Scanner", viewTab model.page (ReportPage Report.Planets) "Planets", viewTab model.page (ReportPage Report.Fleets) "Fleets", viewTab model.page (ReportPage Report.OthersFleets) "Others' Fleets", viewTab model.page (ReportPage Report.Battles) "Battles", viewTab model.page ScoresPage "Score", viewTab model.page ResearchPage "Research", viewTab model.page DesignerPage "Ship Design", button [ class "join-item btn btn-sm max-[90rem]:px-2", onClick (OpenBattlePlans Nothing) ] [ text "Battle Plans" ], button [ class "join-item btn btn-sm max-[90rem]:px-2", disabled (relationsAreFixed model), onClick OpenRelations ] [ text "Player Relations" ], viewTab model.page TechnologiesPage "Technology Browser", viewTab model.page RacePage "Race" ]
            , if model.game == Nothing then
                text ""

              else
                Html.map FromViewMenu (ViewMenu.view { layout = Layout.now model.window model.settings.layout, arrangement = model.settings.layout, playerColors = model.settings.playerColors })
            , model.game |> Maybe.map (viewOrders model) |> Maybe.withDefault (text "")
            , if model.choosesTurn then
                viewOpen model "Open..."

              else if model.problem /= Nothing && model.game == Nothing then
                viewOpen model "Retry"

              else
                text ""
            ]
        , model.problem
            |> Maybe.map
                (\message ->
                    div [ class "alert alert-error rounded-none flex justify-between" ]
                        [ p [ attribute "role" "alert" ] [ text message ]
                        , -- Without a game, the message is all that there is
                          if model.game == Nothing then
                            text ""

                          else
                            button [ class "btn btn-sm btn-ghost", attribute "aria-label" "Close the message", onClick CloseProblem ] [ text "✕" ]
                        ]
                )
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
                            div [ class "absolute inset-0 z-10" ] [ Report.view { change = ChangeReport kind, click = ClickInReport, select = SelectAndReveal, show = Messages.Place >> GoTo, replay = OpenBattle, window = model.window } model.settings.zipOrders game.turn model.settings.reports model.columnMenu kind ]

                        ScoresPage ->
                            div [ class "absolute inset-0 z-10" ] [ Scores.view ChangeScores game.turn model.scores ]

                        ResearchPage ->
                            div [ class "absolute inset-0 z-10" ] [ Research.view { technology = Explain.Technology >> Explain.link Explain, trait = \title explanation -> Explain.link Explain (Explain.Trait title explanation), order = ifOrders model game DecideResearch } game.turn ]

                        TechnologiesPage ->
                            div [ class "absolute inset-0 z-10" ] [ Technologies.view ChangeTechnologies game.turn model.technologies ]

                        DesignerPage ->
                            div [ class "absolute inset-0 z-10" ] [ Designer.view { change = ChangeDesigner, show = ShowTechnology, give = ifOrders model game GiveDesign, ask = Ask } game.turn model.designer ]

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
        , Maybe.map2 (\{ turn } -> Explain.view CloseExplanation model.window turn) model.game model.explained |> Maybe.withDefault (text "")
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
                    (if model.submits && not model.generates then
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
        , if model.generates then
            button [ class "join-item btn btn-sm btn-primary", Html.Attributes.title "F9", onClick Submit, disabled (model.loading || not (canOrder model draft)) ] [ text "Generate" ]

          else
            text ""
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
                    if model.submits && not model.generates && not (Draft.submitted game.draft) then
                        Just Submit

                    else
                        Nothing
                , sending = model.submitting /= Nothing
                , change =
                    if model.submits && not model.generates && Draft.submitted game.draft then
                        Just ChangeOrders

                    else
                        Nothing
                , submitted = Draft.submitted game.draft
                , replaces = Draft.replaces game.draft
                , problem = model.problem
                }
                { received = game.received, turn = game.turn }
                (Draft.orders game.draft)

        RelationsDialog ->
            Relations.view { set = ifOrders model game (Order.ChangeRelation >> Give), close = CloseDialog } game.turn

        BattlePlansDialog state ->
            BattlePlans.view
                { change = ifOrders model game ChangeBattlePlans, choose = BattlePlans.Choose >> ChangeBattlePlans, close = ChangeBattlePlans BattlePlans.Close }
                game.turn
                state

        BattleDialog state ->
            BattleVcr.view { change = PlayBattle, close = CloseDialog } game.received state

        QuestionDialog question ->
            Dialog.ask { answer = Answer, no = CloseDialog } question

        ZipOrdersDialog editor ->
            ZipOrders.view { change = ChangeZipOrders, ok = AcceptZipOrders, cancel = CloseDialog } editor

        CargoDialog state ->
            Cargo.view { change = ChangeCargo, ok = AcceptDialog, cancel = CloseDialog } state

        ShipsDialog state ->
            ShipTransfer.view { change = ChangeShips, ok = AcceptDialog, cancel = CloseDialog } state

        MergeDialog state ->
            MergeFleets.view { change = ChangeMerge, ok = AcceptDialog, cancel = CloseDialog } state

        ParametersDialog ->
            Parameters.view { close = CloseDialog, none = NoOp } game.turn

        ShortcutsDialog ->
            Shortcuts.view { close = CloseDialog, generates = model.generates }

        FindDialog state ->
            Find.view { change = ChangeFind, ok = AcceptFind, cancel = CloseDialog } state

        SaveLayoutDialog name ->
            Rename.view { title = "Save Window Layout", change = ChangeName, ok = AcceptLayoutName, cancel = CloseDialog } name

        RenameDialog { name } ->
            Rename.view { title = "Rename Fleet", change = ChangeName, ok = AcceptDialog, cancel = CloseDialog } name

        ProductionDialog { planet, economy, state, editor } ->
            let
                now =
                    Turn.planetWith planet.id game.turn |> Maybe.withDefault planet

                ( previous, next ) =
                    Report.neighbours model.settings.zipOrders game.turn model.settings.reports (Object.Planet now)

                goTo object =
                    case object of
                        Just (Object.Planet other) ->
                            Just (AcceptProductionAndOpen other)

                        _ ->
                            Nothing

                present =
                    Maybe.withDefault economy now.economy
            in
            case editor of
                Just customizing ->
                    Templates.view { change = ChangeTemplates, ok = AcceptTemplates, cancel = CloseTemplates, nameOf = Turn.nameIn present } customizing

                Nothing ->
                    Production.view
                        { change = ChangeProduction
                        , ok = AcceptDialog
                        , cancel = CloseDialog
                        , previous = goTo previous
                        , next = goTo next
                        , templates = Templates.all game.turn.colonies game.templates
                        , customize = OpenTemplates
                        , diamond = diamondOf model
                        }
                        planet
                        present
                        state


diamondOf : Model -> Diamond.Config Msg
diamondOf { diamond } =
    { state = diamond, toMsg = ChangeDiamond, choose = ChooseInDiamond }


viewOpen : Model -> String -> Html Msg
viewOpen model name =
    button [ class "btn btn-primary btn-sm", classList [ ( "ml-auto", model.game == Nothing ) ], onClick OpenTurn, disabled model.loading ] [ text name ]


viewTab : Page -> Page -> String -> Html Msg
viewTab current page name =
    button
        [ class "join-item btn btn-sm max-[90rem]:px-2"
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


{-| Where each pane is depends on the layout, only in the styles: the map stays the same element. On small screens, the
panes are under the map, in a single column.
-}
viewGame : Model -> Game -> Html Msg
viewGame model ({ turn, shown, map, messages, waypoint } as game) =
    let
        settings =
            model.settings

        layout =
            Layout.now model.window settings.layout

        places =
            Layout.geometry layout settings

        arrangement =
            arrangementOf model (Layout.tilesOf settings)

        -- A phone has no panels
        isWide =
            model.window.width >= 768

        border one =
            Html.map ChangeBorder (Layout.viewBorder layout settings.layout places one)

        tileMenu tile =
            "panel of " ++ Tiles.name tile

        panels present sendTo =
            [ List.map (\( panel, name ) -> { name = name, isNow = Just (panel == present), msg = sendTo panel })
                [ ( Tiles.LeftPanel, "Send to Left Panel" ), ( Tiles.RightPanel, "Send to Right Panel" ), ( Tiles.BottomPanel, "Send to Bottom Panel" ) ]
            ]

        viewPane element name look pane present content =
            element (class look :: class "bg-base-200 flex" :: Layout.part (Layout.PaneOf pane) places)
                [ div [ class "max-md:hidden shrink-0 bg-base-300 border-r border-base-content/25" ]
                    [ Diamond.menuOf (diamondOf model) { name = "Move " ++ name, place = "", look = "w-4 text-sm opacity-50 hover:opacity-100 focus-visible:opacity-100" } [ text "⠿" ] (panels present (SendPane pane)) ]
                , div [ class "grow min-w-0 p-2" ] [ content ]
                ]

        paneOf =
            Layout.placesOf layout settings.layout

        viewTiles look panel =
            div (class look :: class "bg-base-200 p-1" :: Layout.part (Layout.TilesIn panel) places)
                [ Map.commanded map |> Maybe.map (\object -> viewCommand model game layout tileHandle object panel) |> Maybe.withDefault (text "") ]

        tileHandle tile =
            if isWide then
                Diamond.forRightButton (diamondOf model) (tileMenu tile)

            else
                []

        viewWhole panel =
            div
                (id (Tiles.panelId panel)
                    :: class "max-md:hidden pointer-events-none z-10"
                    :: classList [ ( "ring-2 ring-inset ring-primary", Tiles.targetPanel model.drag == Just panel && Tiles.panelOf (model.drag |> Maybe.map .tile |> Maybe.withDefault Tiles.Identity) arrangement /= panel ) ]
                    :: Layout.part (Layout.Whole panel) places
                )
                []
    in
    main_ (id panesId :: class "grow min-h-0 max-md:flex max-md:flex-col" :: Layout.attributes places)
        [ div (class "layout-toolbar" :: Layout.part Layout.Toolbar places)
            [ if settings.layout.toolbar then
                -- Lazy, or a movement of the mouse on the map erases what the player types in a field
                Html.map FromToolbar (Html.Lazy.lazy2 Toolbar.view turn.designs settings)

              else
                text ""
            ]
        , div (class "layout-map max-md:grow min-h-0 flex flex-col" :: Layout.part Layout.Map places)
            [ div [ class "grow min-h-0 relative" ] [ div [ class "absolute inset-0" ] [ Html.map MapMsg (Map.view settings shown waypoint map) ] ]
            , div [ class "shrink-0 max-md:hidden" ]
                [ StatusBar.view turn
                    { selected = Map.selected map
                    , commanded = Map.commanded map
                    , measured = Map.measured map
                    , waypoint = commandedFleet game |> Maybe.andThen (\fleet -> List.map2 Tuple.pair (List.range 1 (List.length fleet.route)) fleet.route |> List.filter (Tuple.first >> (==) waypoint) |> List.head)
                    }
                ]
            ]
        , div [ class "max-md:h-2/5 max-md:shrink-0 max-md:overflow-y-auto max-md:flex max-md:flex-col md:contents bg-base-200" ]
            [ viewPane div "Messages" "layout-messages" Layout.Messages paneOf.messages <|
                if game.writing.isOpen && canWrite model game then
                    Letters.view Write (Messages.envelope True (Write Letters.Done)) turn (Draft.letters game.draft) game.writing

                else
                    Messages.view
                        { move = MoveMessage
                        , showAll = ShowAllMessages
                        , filter = FilterMessages
                        , goto = Follow
                        , show = PointTo
                        , write =
                            if canWrite model game then
                                Just OpenLetters

                            else
                                Nothing
                        }
                        turn
                        messages
            , viewPane aside "Summary" "layout-summary" Layout.Summary paneOf.summary <|
                case Map.selected map of
                    Just object ->
                        Summary.view { select = Select, explain = Explain, detonate = ifOrders model game (Order.Detonate >> Give), setScale = \amount -> SetSettings { settings | mineralScale = amount }, diamond = diamondOf model } settings.mineralScale turn object

                    Nothing ->
                        p [ class "font-bold" ] [ text (Turn.playerName turn turn.player) ]
            , viewTiles "layout-command" Tiles.LeftPanel
            , viewTiles "layout-aside" Tiles.RightPanel
            , viewTiles "layout-below" Tiles.BottomPanel
            ]
        , viewWhole Tiles.LeftPanel
        , viewWhole Tiles.RightPanel
        , viewWhole Tiles.BottomPanel
        , border Layout.Beside
        , border Layout.BesideAside
        , border Layout.OverMessages
        , border Layout.OverSummary
        , border Layout.OverBelow
        , div [] (List.map (\tile -> Diamond.menu (diamondOf model) { name = tileMenu tile, label = "Panel" } (panels (Tiles.panelOf tile arrangement) (SendTile tile))) (Tiles.tilesOf arrangement))
        , Html.map ChangeTiles (Tiles.viewCover model.drag)
        , Html.map ChangeBorder (Layout.viewCover model.border)
        ]


{-| The tiles of one of the panels.
-}
viewCommand : Model -> Game -> Layout.Layout -> (Tiles.Tile -> List (Html.Attribute Msg)) -> Object -> Tiles.Panel -> Html Msg
viewCommand model ({ turn, waypoint } as game) layout handle object =
    let
        settings =
            model.settings

        present =
            game.fueling |> Maybe.map (\state -> Cargo.shown state turn) |> Maybe.withDefault turn

        ( previous, next ) =
            Report.neighbours settings.zipOrders turn settings.reports object
    in
    Command.view
        { tiles = { arrangement = arrangementOf model (Layout.tilesOf settings), drag = model.drag, toMsg = ChangeTiles, handle = handle }
        , small = Layout.isSmall layout
        , other = game.other
        , chooseOther = ChooseOther
        , mode = model.mode
        , setMode = SetMode
        , diamond = diamondOf model
        , select = SelectAndReveal
        , explain = Explain
        , selectWaypoint = SelectWaypoint
        , previous = previous
        , next = next
        , starbases = Report.starbases turn object
        , waypoint = waypoint
        , production = ifOrders model game { change = OpenProduction, clear = \planet -> Give (Order.ChangeQueue planet.id []), packets = \planet target -> EditPlanet planet.id (SetPacketTarget target) }
        , route = commandedFleet game |> Maybe.andThen (\{ number } -> ifOrders model game { edit = EditRoute number, zipOrders = ZipOrders.all settings.zipOrders, customize = OpenZipOrders })
        , fleets = ifOrders model game { cargo = OpenCargo, jettison = OpenJettison, hold = openingHold turn, fuel = { pull = PullFuel, end = GiveFuel }, gift = OpenGift, ships = OpenShips, splitAll = SplitAll, merge = OpenMerge, rename = OpenRename, battlePlan = \{ number } plan -> Give (Order.UseBattlePlan { fleet = number, plan = plan }), battlePlans = .number >> Just >> OpenBattlePlans }
        }
        present
        (Object.refresh present object |> Maybe.withDefault object)
