module Map exposing (Model, Msg, init, select, selected, subscriptions, update, view)

{-| The map: moving, zooming, selecting.

While the player moves, the last image is moved and scaled by the browser. It is only drawn again when
the movement stops, or when its border gets on the screen: drawing at each frame is too slow (see
AGENT/architecture.md).

-}

import Browser.Dom
import Browser.Events
import Canvas
import Html exposing (Html, button, div, text)
import Html.Attributes exposing (attribute, class, id, style, title)
import Html.Events exposing (on, onClick, preventDefaultOn)
import Html.Lazy
import Json.Decode as Decode exposing (Decoder)
import Map.Draw
import Map.Object as Object exposing (Object)
import Map.Viewport as Viewport exposing (Size, Viewport)
import Process
import Settings exposing (Settings)
import Task
import Turn exposing (Turn)


type Model
    = Measuring (Maybe Object)
    | Ready State


type alias State =
    { size : Size
    , now : Viewport
    , drawn : Viewport
    , drag : Maybe Drag
    , movements : Int
    , selected : Maybe Object
    }


type alias Drag =
    { start : ( Float, Float )
    , last : ( Float, Float )
    , moved : Bool
    }


type Msg
    = GotElement (Result Browser.Dom.Error Browser.Dom.Element)
    | Resized
    | PointerDown ( Float, Float )
    | PointerMoved ( Float, Float )
    | PointerUp
    | PointerLeft
    | Wheel ( Float, Float ) Float
    | Zoom Float
    | ShowAll
    | MovementStopped Int


init : ( Model, Cmd Msg )
init =
    ( Measuring Nothing, measure )


measure : Cmd Msg
measure =
    Task.attempt GotElement (Browser.Dom.getElement mapId)


mapId : String
mapId =
    "map"


subscriptions : Sub Msg
subscriptions =
    Browser.Events.onResize (\_ _ -> Resized)


selected : Model -> Maybe Object
selected model =
    case model of
        Measuring object ->
            object

        Ready state ->
            state.selected


select : Object -> Model -> Model
select object model =
    case model of
        Measuring _ ->
            Measuring (Just object)

        Ready state ->
            Ready { state | selected = Just object }


update : Turn -> Msg -> Model -> ( Model, Cmd Msg )
update turn msg model =
    case ( msg, model ) of
        ( Resized, _ ) ->
            ( model, measure )

        ( GotElement (Ok { element }), _ ) ->
            let
                size =
                    { width = element.width, height = element.height }
            in
            case model of
                Measuring object ->
                    let
                        viewport =
                            showAll size turn
                    in
                    ( Ready
                        { size = size
                        , now = viewport
                        , drawn = viewport
                        , drag = Nothing
                        , movements = 0
                        , selected = object
                        }
                    , Cmd.none
                    )

                Ready state ->
                    ( Ready { state | size = size, drawn = state.now }, Cmd.none )

        ( GotElement (Err _), _ ) ->
            ( model, Cmd.none )

        ( _, Measuring _ ) ->
            ( model, Cmd.none )

        ( _, Ready state ) ->
            updateReady turn msg state |> Tuple.mapFirst Ready


updateReady : Turn -> Msg -> State -> ( State, Cmd Msg )
updateReady turn msg state =
    case msg of
        PointerDown point ->
            ( { state | drag = Just { start = point, last = point, moved = False } }, Cmd.none )

        PointerMoved (( x, y ) as point) ->
            case state.drag of
                Nothing ->
                    ( state, Cmd.none )

                Just { start, last, moved } ->
                    if moved || distance start point > 4 then
                        { state | drag = Just { start = start, last = point, moved = True } }
                            |> moveTo (Viewport.moveBy (x - Tuple.first last) (y - Tuple.second last) state.now)

                    else
                        ( state, Cmd.none )

        PointerUp ->
            case state.drag of
                Just { start, moved } ->
                    ( { state
                        | drag = Nothing
                        , selected =
                            if moved then
                                state.selected

                            else
                                Object.next state.selected (Object.near state.now start turn)
                      }
                    , Cmd.none
                    )

                Nothing ->
                    ( state, Cmd.none )

        PointerLeft ->
            ( { state | drag = Nothing }, Cmd.none )

        Wheel point delta ->
            moveTo (Viewport.zoomAt point (1.0015 ^ negate delta) state.now) state

        Zoom factor ->
            moveTo (Viewport.zoomAt ( state.size.width / 2, state.size.height / 2 ) factor state.now) state

        ShowAll ->
            moveTo (showAll state.size turn) state

        MovementStopped movement ->
            if movement == state.movements then
                ( { state | drawn = state.now }, Cmd.none )

            else
                ( state, Cmd.none )

        GotElement _ ->
            ( state, Cmd.none )

        Resized ->
            ( state, Cmd.none )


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
view : Settings -> Turn -> Model -> Html Msg
view settings turn model =
    case model of
        Measuring _ ->
            div [ id mapId, class "relative size-full bg-black" ] []

        Ready state ->
            div [ class "relative size-full" ]
                [ div
                    ([ id mapId
                     , class "absolute inset-0 overflow-hidden bg-black touch-none select-none"
                     , class
                        (if Maybe.withDefault False (Maybe.map .moved state.drag) then
                            "cursor-grabbing"

                         else
                            "cursor-crosshair"
                        )

                     -- For the tests, that click on planets
                     , attribute "data-scale" (String.fromFloat state.now.scale)
                     , attribute "data-x" (String.fromFloat state.now.x)
                     , attribute "data-y" (String.fromFloat state.now.y)
                     ]
                        ++ pointerEvents
                    )
                    [ viewImage settings turn state ]
                , viewButtons
                ]


viewImage : Settings -> Turn -> State -> Html Msg
viewImage settings turn state =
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
        [ Html.Lazy.lazy5 viewCanvas settings state.size state.drawn state.selected turn ]


viewCanvas : Settings -> Size -> Viewport -> Maybe Object -> Turn -> Html Msg
viewCanvas settings size drawn object turn =
    let
        larger =
            { width = size.width + 2 * margin, height = size.height + 2 * margin }
    in
    div [ class "absolute", style "top" (px -margin), style "left" (px -margin) ]
        [ Canvas.toHtml ( round larger.width, round larger.height )
            []
            (Map.Draw.draw settings larger (Viewport.moveBy margin margin drawn) object turn)
        ]


px : Float -> String
px value =
    String.fromFloat value ++ "px"


viewButtons : Html Msg
viewButtons =
    let
        viewButton name label msg =
            button [ class "btn btn-secondary btn-sm btn-square", title name, attribute "aria-label" name, onClick msg ] [ text label ]
    in
    div [ class "absolute top-3 right-3 flex flex-col gap-1" ]
        [ viewButton "Zoom in" "+" (Zoom 1.5)
        , viewButton "Zoom out" "−" (Zoom (1 / 1.5))
        , viewButton "Show the whole map" "⛶" ShowAll
        ]


pointerEvents : List (Html.Attribute Msg)
pointerEvents =
    [ on "pointerdown" (mainButton (Decode.map PointerDown offset))
    , on "pointermove" (Decode.map PointerMoved offset)
    , on "pointerup" (Decode.succeed PointerUp)
    , on "pointerleave" (Decode.succeed PointerLeft)
    , on "pointercancel" (Decode.succeed PointerLeft)
    , preventDefaultOn "wheel" (Decode.map2 (\point delta -> ( Wheel point delta, True )) offset wheelDelta)
    ]


mainButton : Decoder a -> Decoder a
mainButton decoder =
    Decode.field "button" Decode.int
        |> Decode.andThen
            (\number ->
                if number == 0 then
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
