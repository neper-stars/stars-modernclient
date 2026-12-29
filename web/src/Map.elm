module Map exposing (Click, Event(..), Model, Msg, click, commanded, goTo, init, locate, measureAgain, measured, pan, place, refresh, reveal, select, selected, show, subscriptions, update, view, zoomIn, zoomOut, zoomTo)

{-| The map: moving, zooming, selecting.

While the player moves, the last image is moved and scaled by the browser. It is only drawn again when
the movement stops, or when its border gets on the screen: drawing at each frame is too slow (see
AGENT/architecture.md).

-}

import Browser.Dom
import Browser.Events
import Canvas
import Dict exposing (Dict)
import Format
import Html exposing (Html, button, div, text)
import Html.Attributes exposing (attribute, class, id, style, tabindex, title, type_)
import Html.Events exposing (custom, on, onClick, preventDefaultOn)
import Html.Lazy
import Icon
import Json.Decode as Decode exposing (Decoder)
import Map.Draw
import Map.Object as Object exposing (Object)
import Map.Viewport as Viewport exposing (Place, Size, Viewport)
import Process
import Settings exposing (Settings)
import Svg
import Svg.Attributes
import Task
import Turn exposing (Point, Turn)


type Model
    = Measuring { selected : Maybe Object, commanded : Maybe Object, place : Maybe Place }
    | Ready State


{-| `whole` is true until the player moves the map: then it is shown whole in any window.
-}
type alias State =
    { size : Size
    , whole : Bool
    , now : Viewport
    , drawn : Viewport
    , pointers : Dict Int ( Float, Float )
    , press : Maybe Press
    , movements : Int
    , flashing : Maybe Int
    , flashes : Int
    , selected : Maybe Object
    , commanded : Maybe Object
    , presses : Int
    , menu : Maybe Menu
    , tape : Maybe Tape
    , compass : Maybe Compass
    }


{-| The circle that the player draws, while the tool is in use: a click puts the center, the next one the radius, and another
one begins again. Until the radius is `fixed`, the circle goes to the pointer.
-}
type alias Compass =
    { center : Maybe Point
    , end : Maybe End
    , fixed : Bool
    }


{-| The other end of what the player measures.
-}
type alias End =
    { place : Point, name : String }


{-| The distance that the player measures, from an object. `end` is Nothing until the pointer goes away from it.
-}
type alias Tape =
    { pointer : Int
    , start : Point
    , end : Maybe End
    }


{-| What is at the place of a right click. `current` is the item that has the focus.
-}
type alias Menu =
    { at : ( Float, Float )
    , objects : List Object
    , current : Maybe Int
    }


{-| From the first finger down to the last one up. It is a click if nothing moved.
-}
type alias Press =
    { start : ( Float, Float )
    , touch : Bool
    , moved : Bool
    , keys : Keys
    , handle : Maybe Handle
    }


{-| A waypoint that the player moves, instead of the map: its number, the places before and after it, and where the
pointer is.
-}
type alias Handle =
    { waypoint : Int
    , neighbours : List Point
    , at : ( Float, Float )
    }


type alias Keys =
    { shift : Bool, ctrl : Bool, alt : Bool }


type alias Pointer =
    { id : Int
    , touch : Bool
    , at : ( Float, Float )
    , keys : Keys
    }


{-| What the player asks on the map. A click selects something, or not: see `click`.
-}
type Event
    = Clicked Click
    | DroppedWaypoint Int Click


{-| `place` is under the pointer, and `objects` are those of the nearest place. `planet` is the nearest one. `isNear` tells if the pointer is close enough to
another place.
-}
type alias Click =
    { place : Point
    , objects : List Object
    , planet : Maybe Turn.Planet
    , isNear : Point -> Bool
    , keys : Keys
    }


type Msg
    = GotElement (Result Browser.Dom.Error Browser.Dom.Element)
    | Resized
    | PointerDown Pointer
    | PointerMoved Pointer
    | StartTape Pointer
    | PointerUp Int
    | PointerLost Int
    | Wheel ( Float, Float ) Float
    | Zoom Float
    | ZoomTo Int
    | ShowAll
    | MovementStopped Int
    | Pan Float Float
    | Reveal
    | Show Point
    | Locate
    | GoTo
    | FlashEnded Int
    | HeldFor Int
    | OpenMenu Pointer
    | RightButtonUp Pointer
    | PointAt Int
    | MoveInMenu Int
    | Choose Object
    | CloseMenu
    | UseCompass Bool
    | Ignored


zoomTo : Int -> Msg
zoomTo =
    ZoomTo


zoomIn : Msg
zoomIn =
    Zoom 1.5


zoomOut : Msg
zoomOut =
    Zoom (1 / 1.5)


{-| In parts of the screen.
-}
pan : Float -> Float -> Msg
pan =
    Pan


{-| Moves the map if the selected object is not on the screen.
-}
reveal : Msg
reveal =
    Reveal


{-| Moves the map if this place is not on the screen.
-}
show : Point -> Msg
show =
    Show


{-| The same, and shows the object with a cross, as V in the original.
-}
locate : Msg
locate =
    Locate


{-| Puts the selected object in the middle of the map, and shows it with the cross: the button Goto of the original.
-}
goTo : Msg
goTo =
    GoTo


{-| When the panes around it changed.
-}
measureAgain : Msg
measureAgain =
    Resized


{-| The distance that the player measures now.
-}
measured : Model -> Maybe { start : Point, place : Point, name : String }
measured model =
    case model of
        Ready { tape, compass } ->
            let
                ( from, to ) =
                    case ( tape, compass ) of
                        ( Just { start, end }, _ ) ->
                            ( Just start, end )

                        ( Nothing, Just { center, end } ) ->
                            ( center, end )

                        ( Nothing, Nothing ) ->
                            ( Nothing, Nothing )
            in
            Maybe.map2 (\start other -> { start = start, place = other.place, name = other.name }) from to

        Measuring _ ->
            Nothing


{-| Shows the whole map, or the place where it was. The orders are for the first object of the player.
-}
init : Turn -> Maybe Place -> ( Model, Cmd Msg )
init turn wanted =
    ( Measuring { selected = Nothing, commanded = Object.first Nothing turn, place = wanted }, measure )


{-| Where the map is, to give it to `init` later. Nothing for the whole map. It changes when a movement stops.
-}
place : Model -> Maybe Place
place model =
    case model of
        Measuring measuring ->
            measuring.place

        Ready state ->
            if state.whole then
                Nothing

            else
                Just (Viewport.place state.size state.drawn)


measure : Cmd Msg
measure =
    Task.attempt GotElement (Browser.Dom.getElement mapId)


mapId : String
mapId =
    "map"


{-| `isInFront` is false when something covers the map: Escape is for that first.
-}
subscriptions : Bool -> Model -> Sub Msg
subscriptions isInFront model =
    Sub.batch
        [ Browser.Events.onResize (\_ _ -> Resized)
        , if isInFront && usesCompass model then
            Browser.Events.onKeyDown
                (Decode.field "key" Decode.string
                    |> Decode.andThen
                        (\key ->
                            if key == "Escape" then
                                Decode.succeed (UseCompass False)

                            else
                                Decode.fail "another key"
                        )
                )

          else
            Sub.none
        ]


usesCompass : Model -> Bool
usesCompass model =
    case model of
        Ready { compass } ->
            compass /= Nothing

        Measuring _ ->
            False


selected : Model -> Maybe Object
selected model =
    case model of
        Measuring measuring ->
            measuring.selected

        Ready state ->
            state.selected


{-| The object of the player that receives the orders.
-}
commanded : Model -> Maybe Object
commanded model =
    case model of
        Measuring measuring ->
            measuring.commanded

        Ready state ->
            state.commanded


{-| When orders changed the turn.
-}
refresh : Turn -> Model -> Model
refresh turn model =
    let
        now =
            Maybe.andThen (Object.refresh turn)
    in
    case model of
        Measuring measuring ->
            Measuring { measuring | selected = now measuring.selected, commanded = now measuring.commanded }

        Ready state ->
            Ready { state | selected = now state.selected, commanded = now state.commanded }


{-| An object of the player receives the orders too.
-}
select : Turn -> Object -> Model -> Model
select turn object model =
    case model of
        Measuring measuring ->
            Measuring (choose turn object measuring)

        Ready state ->
            Ready (choose turn object state)


choose : Turn -> Object -> { a | selected : Maybe Object, commanded : Maybe Object } -> { a | selected : Maybe Object, commanded : Maybe Object }
choose turn object state =
    { state
        | selected = Just object
        , commanded =
            if Object.isOf turn.player object then
                Just object

            else
                state.commanded
    }


{-| `stops` are the places of the route that the player can change, the first one is where the fleet is.
-}
update : Turn -> List Point -> Msg -> Model -> ( Model, Cmd Msg, Maybe Event )
update turn stops msg model =
    let
        ( updated, cmd ) =
            move turn stops msg model
    in
    ( updated, cmd, event turn msg model )


event : Turn -> Msg -> Model -> Maybe Event
event turn msg model =
    case ( msg, model ) of
        ( PointerUp id, Ready { pointers, press, now, compass } ) ->
            case ( Dict.get id pointers, press, compass ) of
                ( Just at, Just one, Nothing ) ->
                    let
                        clickAt point =
                            let
                                away other =
                                    distance point (Viewport.toScreen now other)
                            in
                            { place = Viewport.fromScreen now point
                            , objects = Object.near (reach one) now point turn
                            , planet = turn.planets |> List.filter (\{ position } -> away position <= reach one) |> List.sortBy (.position >> away) |> List.head
                            , isNear = \other -> away other <= reach one
                            , keys = one.keys
                            }
                    in
                    case ( one.moved, one.handle ) of
                        ( False, _ ) ->
                            Just (Clicked (clickAt one.start))

                        ( True, Just { waypoint } ) ->
                            Just (DroppedWaypoint waypoint (clickAt at))

                        ( True, Nothing ) ->
                            Nothing

                _ ->
                    Nothing

        _ ->
            Nothing


move : Turn -> List Point -> Msg -> Model -> ( Model, Cmd Msg )
move turn stops msg model =
    case ( msg, model ) of
        ( Resized, _ ) ->
            ( model, measure )

        ( GotElement (Ok { element }), _ ) ->
            let
                size =
                    { width = element.width, height = element.height }
            in
            case model of
                Measuring measuring ->
                    let
                        viewport =
                            measuring.place |> Maybe.map (Viewport.at size) |> Maybe.withDefault (showAll size turn)
                    in
                    ( Ready
                        { size = size
                        , whole = measuring.place == Nothing
                        , now = viewport
                        , drawn = viewport
                        , pointers = Dict.empty
                        , press = Nothing
                        , movements = 0
                        , flashing = Nothing
                        , flashes = 0
                        , selected = measuring.selected
                        , commanded = measuring.commanded
                        , presses = 0
                        , menu = Nothing
                        , tape = Nothing
                        , compass = Nothing
                        }
                    , Cmd.none
                    )

                Ready state ->
                    let
                        shownNow =
                            if state.whole then
                                showAll size turn

                            else
                                state.now
                    in
                    ( Ready { state | size = size, now = shownNow, drawn = shownNow, menu = Nothing }, Cmd.none )

        ( GotElement (Err _), _ ) ->
            ( model, Cmd.none )

        ( _, Measuring _ ) ->
            ( model, Cmd.none )

        ( _, Ready state ) ->
            updateReady turn stops msg state |> Tuple.mapFirst Ready


updateReady : Turn -> List Point -> Msg -> State -> ( State, Cmd Msg )
updateReady turn stops msg state =
    case msg of
        PointerDown { id, touch, at, keys } ->
            if Dict.size state.pointers < 2 then
                ( { state
                    | pointers = Dict.insert id at state.pointers
                    , presses = state.presses + 1
                    , menu = Nothing
                    , press =
                        case state.press of
                            Just press ->
                                -- A second finger
                                Just { press | moved = True, handle = Nothing }

                            Nothing ->
                                let
                                    press =
                                        { start = at, touch = touch, moved = state.menu /= Nothing, keys = keys, handle = Nothing }
                                in
                                Just
                                    { press
                                        | handle =
                                            if state.compass == Nothing then
                                                handleAt at (reach press) state.now stops

                                            else
                                                Nothing
                                    }
                  }
                , if touch then
                    Process.sleep holding |> Task.perform (\() -> HeldFor (state.presses + 1))

                  else
                    Cmd.none
                )

            else
                ( state, Cmd.none )

        StartTape { id, at } ->
            ( { state
                | menu = Nothing
                , tape = Object.near (1 / 0) state.now at turn |> List.head |> Maybe.map (\object -> { pointer = id, start = Object.position object, end = Nothing })
              }
            , Cmd.none
            )

        PointerMoved ({ id, at } as moving) ->
            case ( Dict.get id state.pointers, state.press ) of
                ( Just last, Just press ) ->
                    let
                        moved =
                            { state | pointers = Dict.insert id at state.pointers, press = Just { press | moved = True } }
                    in
                    case Dict.values (Dict.remove id state.pointers) of
                        other :: _ ->
                            moveTo (Viewport.pinch ( last, other ) ( at, other ) state.now) moved

                        [] ->
                            if not press.moved && distance press.start at <= tremble press then
                                ( state, Cmd.none )

                            else if press.handle /= Nothing then
                                ( { moved | press = Just { press | moved = True, handle = Maybe.map (\handle -> { handle | at = at }) press.handle } }, Cmd.none )

                            else
                                moveTo (Viewport.moveBy (Tuple.first at - Tuple.first last) (Tuple.second at - Tuple.second last) state.now) moved

                _ ->
                    ( { state
                        | tape = Maybe.map (stretch turn state.now moving) state.tape
                        , compass = Maybe.map (open (endAt turn state.now moving)) state.compass
                      }
                    , Cmd.none
                    )

        PointerUp id ->
            let
                released =
                    release id state
            in
            case ( state.press, Dict.member id state.pointers ) of
                ( Just press, True ) ->
                    if press.moved then
                        ( released, Cmd.none )

                    else
                        ( { released | compass = Maybe.map (put (endAt turn state.now { at = press.start, touch = press.touch, keys = press.keys })) state.compass }, Cmd.none )

                _ ->
                    ( released, Cmd.none )

        UseCompass isUsed ->
            ( { state
                | compass =
                    if isUsed then
                        Just { center = Nothing, end = Nothing, fixed = False }

                    else
                        Nothing
              }
            , Cmd.none
            )

        PointerLost id ->
            ( release id state, Cmd.none )

        Wheel point delta ->
            moveTo (Viewport.zoomAt point (1.0015 ^ negate delta) state.now) state

        Zoom factor ->
            moveTo (Viewport.zoomAt ( state.size.width / 2, state.size.height / 2 ) factor state.now) state

        -- As in the original, 100% is one pixel for a light-year
        ZoomTo percent ->
            moveTo (Viewport.zoomAt ( state.size.width / 2, state.size.height / 2 ) (toFloat percent / 100 / state.now.scale) state.now) state

        ShowAll ->
            moveTo (showAll state.size turn) state |> Tuple.mapFirst (\moved -> { moved | whole = True })

        Pan x y ->
            moveTo (Viewport.moveBy (x * state.size.width) (y * state.size.height) state.now) state

        Reveal ->
            revealSelected state

        Show point ->
            revealPoint point state

        Locate ->
            if state.selected == Nothing then
                ( state, Cmd.none )

            else
                let
                    ( revealed, cmd ) =
                        revealSelected state
                in
                flash revealed |> Tuple.mapSecond (\flashing -> Cmd.batch [ cmd, flashing ])

        GoTo ->
            case state.selected of
                Just object ->
                    let
                        centered =
                            Viewport.centerWithin (List.map .position turn.planets) state.size (Object.position object) state.now

                        ( moved, cmd ) =
                            if centered == state.now then
                                ( state, Cmd.none )

                            else
                                moveTo centered state
                    in
                    flash moved |> Tuple.mapSecond (\flashing -> Cmd.batch [ cmd, flashing ])

                Nothing ->
                    ( state, Cmd.none )

        -- The end of an earlier one does not hide the cross
        FlashEnded number ->
            ( { state
                | flashing =
                    if state.flashing == Just number then
                        Nothing

                    else
                        state.flashing
              }
            , Cmd.none
            )

        -- A finger that stays opens the menu: not all browsers make a right click of it
        HeldFor number ->
            case ( state.press, number == state.presses ) of
                ( Just press, True ) ->
                    if press.moved then
                        ( state, Cmd.none )

                    else
                        openMenu turn press.start (reach press) state

                _ ->
                    ( state, Cmd.none )

        OpenMenu one ->
            openMenu turn one.at (reach one) state

        -- As in the original: press, go to an object, release. A click without moving leaves the menu open
        RightButtonUp one ->
            let
                released =
                    release one.id state

                isAway menu =
                    distance menu.at one.at > tremble one
            in
            if Maybe.map isAway state.menu == Just True then
                ( { released | menu = Nothing }, Cmd.none )

            else
                ( released, Cmd.none )

        PointAt item ->
            ( { state | menu = Maybe.map (\menu -> { menu | current = Just item }) state.menu }, focus (itemId item) )

        MoveInMenu step ->
            case state.menu of
                Just menu ->
                    let
                        item =
                            case menu.current of
                                Just current ->
                                    modBy (List.length menu.objects) (current + step)

                                Nothing ->
                                    if step > 0 then
                                        0

                                    else
                                        List.length menu.objects - 1
                    in
                    ( { state | menu = Just { menu | current = Just item } }, focus (itemId item) )

                Nothing ->
                    ( state, Cmd.none )

        Choose object ->
            ( choose turn object { state | menu = Nothing }, Cmd.none )

        CloseMenu ->
            ( { state | menu = Nothing }, Cmd.none )

        Ignored ->
            ( state, Cmd.none )

        MovementStopped movement ->
            if movement == state.movements then
                ( { state | drawn = state.now }, Cmd.none )

            else
                ( state, Cmd.none )

        GotElement _ ->
            ( state, Cmd.none )

        Resized ->
            ( state, Cmd.none )


{-| As in the original, what the player measures goes to the objects that are near, but not with Shift.
-}
endAt : Turn -> Viewport -> { a | at : ( Float, Float ), touch : Bool, keys : Keys } -> End
endAt turn now one =
    let
        space =
            { place = Viewport.fromScreen now one.at, name = "Deep Space" }
    in
    if one.keys.shift then
        space

    else
        Object.near (reach one) now one.at turn
            |> List.head
            |> Maybe.map (\object -> { place = Object.position object, name = Object.name turn object })
            |> Maybe.withDefault space


{-| The pointer moves.
-}
open : End -> Compass -> Compass
open end drawing =
    if drawing.center == Nothing || drawing.fixed then
        drawing

    else if drawing.center == Just end.place then
        { drawing | end = Nothing }

    else
        { drawing | end = Just end }


{-| The player clicks.
-}
put : End -> Compass -> Compass
put end drawing =
    if drawing.center == Nothing || drawing.fixed then
        { center = Just end.place, end = Nothing, fixed = False }

    else if drawing.center == Just end.place then
        drawing

    else
        { drawing | end = Just end, fixed = True }


stretch : Turn -> Viewport -> Pointer -> Tape -> Tape
stretch turn now moving tape =
    let
        end =
            endAt turn now moving

        isClose =
            abs (end.place.x - tape.start.x) < 3 && abs (end.place.y - tape.start.y) < 3
    in
    if moving.id /= tape.pointer || (tape.end == Nothing && isClose) then
        tape

    else
        { tape | end = Just end }


{-| The press that opens it does not select anything. Without anything there, there is no menu.
-}
openMenu : Turn -> ( Float, Float ) -> Float -> State -> ( State, Cmd Msg )
openMenu turn at within state =
    let
        pressed =
            { state | press = Maybe.map (\press -> { press | moved = True, handle = Nothing }) state.press }
    in
    case Object.near within state.now at turn of
        [] ->
            ( { pressed | menu = Nothing }, Cmd.none )

        objects ->
            ( { pressed | menu = Just { at = at, objects = objects, current = Nothing } }, focus menuId )


focus : String -> Cmd Msg
focus =
    Browser.Dom.focus >> Task.attempt (always Ignored)


menuId : String
menuId =
    "map-menu"


itemId : Int -> String
itemId number =
    menuId ++ "-" ++ String.fromInt number


{-| How long a finger stays to open the menu, in milliseconds.
-}
holding : Float
holding =
    500


{-| Longer than the 150 ms of the original, that waited for nothing else.
-}
flash : State -> ( State, Cmd Msg )
flash state =
    let
        number =
            state.flashes + 1
    in
    ( { state | flashing = Just number, flashes = number }
    , Process.sleep 600 |> Task.perform (\() -> FlashEnded number)
    )


revealSelected : State -> ( State, Cmd Msg )
revealSelected state =
    case Maybe.map Object.position state.selected of
        Just point ->
            revealPoint point state

        Nothing ->
            ( state, Cmd.none )


revealPoint : Point -> State -> ( State, Cmd Msg )
revealPoint point state =
    if Viewport.contains state.size state.now point then
        ( state, Cmd.none )

    else
        moveTo (Viewport.center state.size point state.now) state


{-| As in the original, the first click on a place shows what is there, and the others give the orders to what the player
has there. Without anything of the player, they show the rest of what is there.
-}
click : Turn -> List Object -> Model -> Model
click turn objects model =
    let
        again =
            Maybe.map Object.position (selected model) == (List.head objects |> Maybe.map Object.position)
    in
    case ( again, Object.command turn.player (commanded model) objects, model ) of
        ( True, Just object, Ready state ) ->
            Ready { state | selected = Just object, commanded = Just object }

        ( _, _, Ready state ) ->
            Ready { state | selected = Object.next state.selected objects }

        ( _, _, Measuring _ ) ->
            model


{-| The waypoint under the pointer, but not where the fleet is.
-}
handleAt : ( Float, Float ) -> Float -> Viewport -> List Point -> Maybe Handle
handleAt at within viewport stops =
    stops
        |> List.indexedMap (\index stop -> { waypoint = index, distance = distance at (Viewport.toScreen viewport stop) })
        |> List.filter (\stop -> stop.waypoint > 0 && stop.distance <= within)
        |> List.sortBy .distance
        |> List.head
        |> Maybe.map
            (\{ waypoint } ->
                { waypoint = waypoint
                , neighbours = List.take 1 (List.drop (waypoint - 1) stops) ++ List.take 1 (List.drop (waypoint + 1) stops)
                , at = at
                }
            )


release : Int -> State -> State
release id state =
    let
        pointers =
            Dict.remove id state.pointers
    in
    { state
        | pointers = pointers
        , tape =
            if Maybe.map .pointer state.tape == Just id then
                Nothing

            else
                state.tape
        , press =
            if Dict.isEmpty pointers then
                Nothing

            else
                state.press
    }


{-| Fingers are less precise than a mouse, in pixels: how far a click can move, and how far it finds something.
-}
tremble : { a | touch : Bool } -> Float
tremble { touch } =
    if touch then
        10

    else
        4


reach : { a | touch : Bool } -> Float
reach { touch } =
    if touch then
        28

    else
        14


showAll : Size -> Turn -> Viewport
showAll size turn =
    Viewport.fit size (List.map .position turn.planets)


moveTo : Viewport -> State -> ( State, Cmd Msg )
moveTo viewport state =
    let
        movements =
            state.movements + 1
    in
    ( { state
        | now = viewport
        , whole = False
        , menu = Nothing
        , movements = movements
        , drawn =
            if Viewport.covers state.size margin state.drawn viewport then
                state.drawn

            else
                viewport
      }
    , Process.sleep 120 |> Task.perform (\() -> MovementStopped movements)
    )


distance : ( Float, Float ) -> ( Float, Float ) -> Float
distance ( x1, y1 ) ( x2, y2 ) =
    sqrt ((x1 - x2) ^ 2 + (y1 - y2) ^ 2)


{-| The image goes beyond the borders of the screen by this number of pixels.
-}
margin : Float
margin =
    300



-- VIEW


{-| The turn is the one of `Settings.shown`, and changes with the settings only.
-}
view : Settings -> Turn -> Int -> Model -> Html Msg
view settings turn waypoint model =
    case model of
        Measuring _ ->
            div [ id mapId, class "relative size-full bg-black" ] []

        Ready state ->
            div [ class "relative size-full" ]
                [ div
                    ([ id mapId
                     , class "absolute inset-0 overflow-hidden bg-black touch-none select-none"
                     , class
                        (if Maybe.withDefault False (Maybe.map .moved state.press) then
                            "cursor-grabbing"

                         else
                            "cursor-crosshair"
                        )
                     , style "cursor" (compassCursor state)

                     -- For the tests, that click on planets
                     , attribute "data-scale" (String.fromFloat state.now.scale)
                     , attribute "data-x" (String.fromFloat state.now.x)
                     , attribute "data-y" (String.fromFloat state.now.y)
                     ]
                        ++ pointerEvents (state.menu /= Nothing)
                    )
                    [ viewImage settings turn waypoint state, viewFlash state, viewHandle state, viewTape state, viewCompass state ]
                , viewButtons (state.compass /= Nothing)
                , state.menu |> Maybe.map (viewMenu turn state) |> Maybe.withDefault (text "")
                ]


{-| The line. The status bar has the distance.
-}
viewTape : State -> Html msg
viewTape { now, tape } =
    case tape |> Maybe.andThen (\{ start, end } -> Maybe.map (Tuple.pair start) end) of
        Just ( start, end ) ->
            let
                ( x1, y1 ) =
                    Viewport.toScreen now start

                ( x2, y2 ) =
                    Viewport.toScreen now end.place
            in
            div [ class "pointer-events-none" ]
                [ Svg.svg [ Svg.Attributes.class "absolute inset-0 size-full" ]
                    [ Svg.line
                        [ Svg.Attributes.x1 (String.fromFloat x1)
                        , Svg.Attributes.y1 (String.fromFloat y1)
                        , Svg.Attributes.x2 (String.fromFloat x2)
                        , Svg.Attributes.y2 (String.fromFloat y2)
                        , Svg.Attributes.stroke "#fff"
                        ]
                        []
                    ]
                ]

        Nothing ->
            text ""


{-| A small cross, whose middle is where the click goes, and the compass next to it. Empty for another cursor.
-}
compassCursor : State -> String
compassCursor { press, compass } =
    let
        escaped =
            String.replace "<" "%3C" >> String.replace ">" "%3E" >> String.replace "#" "%23"

        -- Around the middle of the pixel (7, 24), for the lines to be sharp
        cross =
            "M7.5 17v15M0 24.5h15"

        line color width shape =
            "<path stroke='" ++ color ++ "' stroke-width='" ++ width ++ "' d='" ++ shape ++ "'/>"

        image =
            "url(\"data:image/svg+xml,"
                ++ escaped
                    ("<svg xmlns='http://www.w3.org/2000/svg' width='32' height='32' fill='none'>"
                        ++ line "#000" "3" cross
                        ++ line "#fff" "1" cross
                        ++ "<g transform='translate(11.5 0) scale(.85)' stroke-linecap='round' stroke-linejoin='round'>"
                        ++ line "#000" "4" Icon.compassPath
                        ++ line "#fff" "2" Icon.compassPath
                        ++ "</g></svg>"
                    )
                ++ "\") 7 24, crosshair"
    in
    if compass == Nothing || Maybe.map .moved press == Just True then
        ""

    else
        image


{-| The center, then the circle and its radius, with its length next to the center.
-}
viewCompass : State -> Html msg
viewCompass { now, compass } =
    case compass |> Maybe.andThen (\{ center, end } -> Maybe.map (\middle -> ( middle, end )) center) of
        Just ( center, end ) ->
            let
                ( x, y ) =
                    Viewport.toScreen now center

                middle =
                    Svg.circle [ Svg.Attributes.cx (String.fromFloat x), Svg.Attributes.cy (String.fromFloat y), Svg.Attributes.r "3", Svg.Attributes.fill "#fff" ] []
            in
            Svg.svg [ Svg.Attributes.class "absolute inset-0 size-full pointer-events-none", attribute "data-testid" "compass" ]
                (middle :: (end |> Maybe.map (viewRadius now center) |> Maybe.withDefault []))

        Nothing ->
            text ""


viewRadius : Viewport -> Point -> End -> List (Html msg)
viewRadius now center end =
    let
        ( x1, y1 ) =
            Viewport.toScreen now center

        ( x2, y2 ) =
            Viewport.toScreen now end.place

        angle =
            atan2 (y2 - y1) (x2 - x1) * 180 / pi

        -- The text follows the radius, but is never upside down
        ( turned, side, anchor ) =
            if abs angle > 90 then
                ( angle + 180, -1, "end" )

            else
                ( angle, 1, "start" )
    in
    [ Svg.circle
        [ Svg.Attributes.cx (String.fromFloat x1)
        , Svg.Attributes.cy (String.fromFloat y1)
        , Svg.Attributes.r (String.fromFloat (distance ( x1, y1 ) ( x2, y2 )))
        , Svg.Attributes.fill "#fff"
        , Svg.Attributes.fillOpacity "0.06"
        , Svg.Attributes.stroke "#fff"
        ]
        []
    , Svg.line
        [ Svg.Attributes.x1 (String.fromFloat x1)
        , Svg.Attributes.y1 (String.fromFloat y1)
        , Svg.Attributes.x2 (String.fromFloat x2)
        , Svg.Attributes.y2 (String.fromFloat y2)
        , Svg.Attributes.stroke "#fff"
        ]
        []
    , Svg.text_
        [ Svg.Attributes.x (String.fromFloat (x1 + side * 12))
        , Svg.Attributes.y (String.fromFloat (y1 - 6))
        , Svg.Attributes.transform ("rotate(" ++ String.join " " (List.map String.fromFloat [ turned, x1, y1 ]) ++ ")")
        , Svg.Attributes.textAnchor anchor
        , Svg.Attributes.fontSize "13"
        , Svg.Attributes.fill "#fff"
        , Svg.Attributes.stroke "#000"
        , Svg.Attributes.strokeWidth "3"
        , style "paint-order" "stroke"
        ]
        [ Svg.text (Format.exactDistance center end.place ++ " l.y.") ]
    ]


{-| The flights to a waypoint and from it, while the player moves it.
-}
viewHandle : State -> Html msg
viewHandle { now, press } =
    case press |> Maybe.andThen .handle of
        Just { neighbours, at } ->
            let
                ( x, y ) =
                    at

                line other =
                    let
                        ( ox, oy ) =
                            Viewport.toScreen now other
                    in
                    Svg.line
                        [ Svg.Attributes.x1 (String.fromFloat ox)
                        , Svg.Attributes.y1 (String.fromFloat oy)
                        , Svg.Attributes.x2 (String.fromFloat x)
                        , Svg.Attributes.y2 (String.fromFloat y)
                        , Svg.Attributes.stroke "#0ff"
                        , Svg.Attributes.strokeWidth "1.5"
                        , Svg.Attributes.strokeDasharray "6 4"
                        ]
                        []
            in
            Svg.svg [ Svg.Attributes.class "absolute inset-0 size-full pointer-events-none" ] (List.map line neighbours)

        Nothing ->
            text ""


viewImage : Settings -> Turn -> Int -> State -> Html Msg
viewImage settings turn waypoint state =
    let
        { x, y, scale } =
            Viewport.transform state.drawn state.now
    in
    div
        [ class "absolute top-0 left-0 pointer-events-none"
        , style "transform-origin" "0 0"
        , style "will-change" "transform"
        , style "transform"
            ("translate("
                ++ String.fromFloat x
                ++ "px,"
                ++ String.fromFloat y
                ++ "px) scale("
                ++ String.fromFloat scale
                ++ ")"
            )
        ]
        [ Html.Lazy.lazy7 viewCanvas settings state.size state.drawn state.selected state.commanded waypoint turn ]


viewCanvas : Settings -> Size -> Viewport -> Maybe Object -> Maybe Object -> Int -> Turn -> Html Msg
viewCanvas settings size drawn object receiver waypoint turn =
    let
        larger =
            { width = size.width + 2 * margin, height = size.height + 2 * margin }
    in
    div [ class "absolute", style "top" (px -margin), style "left" (px -margin) ]
        [ Canvas.toHtml ( round larger.width, round larger.height )
            []
            (Map.Draw.draw settings larger (Viewport.moveBy margin margin drawn) { selected = object, commanded = receiver, waypoint = waypoint } turn)
        ]


px : Float -> String
px value =
    String.fromFloat value ++ "px"


{-| As the menu of the original: the planet, the fleets, then the rest, with a mark on what receives the orders.
-}
viewMenu : Turn -> State -> Menu -> Html Msg
viewMenu turn state { at, objects } =
    let
        ( x, y ) =
            at

        -- Towards the side that has the most place
        ( across, left ) =
            if x > state.size.width / 2 then
                ( "right", state.size.width - x )

            else
                ( "left", x )

        ( along, top ) =
            if y > state.size.height / 2 then
                ( "bottom", state.size.height - y )

            else
                ( "top", y )

        group object =
            if Object.isPlanet object then
                0

            else if Object.isFleet object then
                1

            else
                2

        isMarked object =
            Maybe.map (Object.same object) state.commanded == Just True

        item before number object =
            div
                [ attribute "role" "none"
                , class
                    (if Maybe.withDefault (group object) (Maybe.map group before) /= group object then
                        "border-t border-base-content/20 mt-1 pt-1"

                     else
                        ""
                    )
                ]
                [ button
                    [ type_ "button"
                    , id (itemId number)
                    , attribute "role" "menuitemradio"
                    , attribute "aria-checked"
                        (if isMarked object then
                            "true"

                         else
                            "false"
                        )
                    , tabindex -1
                    , class "flex gap-2 w-full px-2 py-1 pointer-coarse:py-2 text-left whitespace-nowrap cursor-pointer hover:bg-primary focus:bg-primary outline-none"
                    , onClick (Choose object)
                    , on "pointerup" (withButton 2 (Decode.succeed (Choose object)))
                    , on "pointerenter" (Decode.succeed (PointAt number))
                    ]
                    [ div [ class "w-3 shrink-0", attribute "aria-hidden" "true" ]
                        [ text
                            (if isMarked object then
                                "✓"

                             else
                                ""
                            )
                        ]
                    , text (Object.name turn object)
                    ]
                ]
    in
    div
        [ id menuId
        , attribute "role" "menu"
        , attribute "aria-label" "Objects here"
        , tabindex -1
        , class "absolute z-10 overflow-y-auto max-w-full py-1 bg-base-300 border border-base-content/30 shadow-lg text-sm outline-none"
        , style across (px left)
        , style along (px top)
        , style "max-height" (px (state.size.height - top - 4))
        , on "focusout" (leaving |> Decode.map (always CloseMenu))
        , custom "keydown" menuKey
        , preventDefaultOn "contextmenu" (Decode.succeed ( Ignored, True ))
        ]
        (List.map3 item (Nothing :: List.map Just objects) (List.range 0 (List.length objects - 1)) objects)


{-| Fails when the focus stays in the menu.
-}
leaving : Decoder ()
leaving =
    Decode.field "relatedTarget" (Decode.nullable (Decode.field "id" Decode.string))
        |> Decode.andThen
            (\to ->
                if Maybe.map (String.startsWith menuId) to == Just True then
                    Decode.fail "still in the menu"

                else
                    Decode.succeed ()
            )


{-| The keys of the menu are not for the map too.
-}
menuKey : Decoder { message : Msg, stopPropagation : Bool, preventDefault : Bool }
menuKey =
    Decode.field "key" Decode.string
        |> Decode.andThen
            (\key ->
                case key of
                    "ArrowDown" ->
                        Decode.succeed (MoveInMenu 1)

                    "ArrowUp" ->
                        Decode.succeed (MoveInMenu -1)

                    "Escape" ->
                        Decode.succeed CloseMenu

                    "Tab" ->
                        Decode.succeed CloseMenu

                    _ ->
                        Decode.fail "another key"
            )
        |> Decode.map (\msg -> { message = msg, stopPropagation = True, preventDefault = True })


{-| As in the original, two yellow lines that cross on the selected object. They go through the whole map.
-}
viewFlash : State -> Html msg
viewFlash state =
    case ( state.flashing, state.selected ) of
        ( Just _, Just object ) ->
            let
                ( x, y ) =
                    Viewport.toScreen state.now (Object.position object)

                line angle =
                    div [ class "absolute h-0.5 bg-yellow-300", style "width" "300vmax", style "left" "-150vmax", style "transform" ("rotate(" ++ angle ++ ")") ] []
            in
            div [ class "absolute pointer-events-none", attribute "data-testid" "flash", style "left" (px x), style "top" (px y) ]
                [ line "45deg", line "-45deg" ]

        _ ->
            text ""


viewButtons : Bool -> Html Msg
viewButtons hasCompass =
    let
        look =
            "btn btn-sm btn-square pointer-coarse:btn-md "

        viewButton name label msg =
            button [ class (look ++ "btn-secondary"), title name, attribute "aria-label" name, onClick msg ] [ text label ]

        ( color, pressed ) =
            if hasCompass then
                ( "btn-primary", "true" )

            else
                ( "btn-secondary", "false" )
    in
    div [ class "absolute top-3 right-3 flex flex-col gap-1" ]
        [ viewButton "Zoom in" "+" zoomIn
        , viewButton "Zoom out" "−" zoomOut
        , viewButton "Show the whole map" "⛶" ShowAll
        , button
            [ class (look ++ color)
            , title "Measure Distance"
            , attribute "aria-label" "Measure Distance"
            , attribute "aria-pressed" pressed
            , onClick (UseCompass (not hasCompass))
            ]
            [ Icon.compass ]
        ]


{-| The finger that opened the menu makes a click when it leaves, that must not reach the menu.
-}
pointerEvents : Bool -> List (Html.Attribute Msg)
pointerEvents hasMenu =
    [ on "pointerdown" (Decode.oneOf [ mainButton (Decode.map PointerDown pointer), measuringButton (Decode.map StartTape pointer), withButton 2 (Decode.map OpenMenu pointer) ])

    -- The middle button does not scroll
    , preventDefaultOn "mousedown" (withButton 1 (Decode.succeed ( Ignored, True )))
    , on "pointermove" (Decode.map PointerMoved pointer)
    , on "pointerup" (Decode.oneOf [ withButton 2 (Decode.map RightButtonUp pointer), Decode.map PointerUp pointerId ])
    , on "pointerleave" (Decode.map PointerLost pointerId)
    , on "pointercancel" (Decode.map PointerLost pointerId)
    , preventDefaultOn "touchend" (Decode.succeed ( Ignored, hasMenu ))
    , preventDefaultOn "contextmenu" (Decode.succeed ( Ignored, True ))
    , preventDefaultOn "wheel" (Decode.map2 (\point delta -> ( Wheel point delta, True )) offset wheelDelta)
    ]


pointer : Decoder Pointer
pointer =
    Decode.map4 Pointer
        pointerId
        (Decode.field "pointerType" (Decode.map ((==) "touch") Decode.string))
        offset
        (Decode.map3 Keys (Decode.field "shiftKey" Decode.bool) (Decode.field "ctrlKey" Decode.bool) (Decode.field "altKey" Decode.bool))


pointerId : Decoder Int
pointerId =
    Decode.field "pointerId" Decode.int


mainButton : Decoder a -> Decoder a
mainButton =
    withButton 0


{-| The middle button, or the right one with Shift.
-}
measuringButton : Decoder a -> Decoder a
measuringButton decoder =
    Decode.oneOf
        [ withButton 1 decoder
        , Decode.field "shiftKey" Decode.bool
            |> Decode.andThen
                (\shift ->
                    if shift then
                        withButton 2 decoder

                    else
                        Decode.fail "the menu"
                )
        ]


withButton : Int -> Decoder a -> Decoder a
withButton wanted decoder =
    Decode.field "button" Decode.int
        |> Decode.andThen
            (\number ->
                if number == wanted then
                    decoder

                else
                    Decode.fail "another button"
            )


{-| From the corner of the map: what is inside it does not receive events.
-}
offset : Decoder ( Float, Float )
offset =
    Decode.map2 Tuple.pair
        (Decode.field "offsetX" Decode.float)
        (Decode.field "offsetY" Decode.float)


{-| In pixels, although some browsers count in lines.
-}
wheelDelta : Decoder Float
wheelDelta =
    Decode.map2
        (\delta mode ->
            if mode == 1 then
                delta * 30

            else
                delta
        )
        (Decode.field "deltaY" Decode.float)
        (Decode.field "deltaMode" Decode.int)
