module Bench exposing (main)

{-| How fast can the map be drawn? 1,000 planets and 2,000 fleets, moved and zoomed at each frame.

What is drawn follows the map of craig-stars: scanners, minefields, routes, planets with a ring,
fleets with their heading, names and numbers of ships.

-}

import Browser
import Browser.Events
import Canvas exposing (Point, Renderable)
import Canvas.Settings exposing (fill, stroke)
import Canvas.Settings.Advanced exposing (alpha)
import Canvas.Settings.Line exposing (lineDash, lineWidth)
import Canvas.Settings.Text as Text
import Color exposing (Color)
import Html exposing (Html, div, pre, text)
import Html.Attributes exposing (id, style)
import Html.Lazy


main : Program { width : Int, height : Int } Model Msg
main =
    Browser.element
        { init = \size -> ( { size = size, world = world, stage = 0, frame = 0, deltas = [], results = [] }, Cmd.none )
        , update = \msg model -> ( update msg model, Cmd.none )
        , subscriptions =
            \model ->
                if model.stage < List.length stages then
                    Browser.Events.onAnimationFrameDelta Frame

                else
                    Sub.none
        , view = view
        }



-- WORLD


type alias World =
    { planets : List { x : Float, y : Float, name : String, owner : Int }
    , fleets : List { x : Float, y : Float, toX : Float, toY : Float, owner : Int, ships : String }
    , scanners : List { x : Float, y : Float, range : Float }
    , minefields : List { x : Float, y : Float, radius : Float }
    }


{-| Light-years on each side.
-}
worldSize : Float
worldSize =
    2000


world : World
world =
    { planets =
        List.range 1 1000
            |> List.map (\i -> { x = place i 1, y = place i 2, name = "Planet " ++ String.fromInt i, owner = modBy 6 i })
    , fleets =
        List.range 1 2000
            |> List.map
                (\i ->
                    let
                        ( x, y ) =
                            ( place i 3, place i 4 )
                    in
                    { x = x
                    , y = y
                    , toX = x + place i 5 / 10 - 100
                    , toY = y + place i 6 / 10 - 100
                    , owner = modBy 6 i
                    , ships = String.fromInt (1 + modBy 40 i)
                    }
                )
    , scanners = List.range 1 300 |> List.map (\i -> { x = place i 7, y = place i 8, range = 50 + place i 9 / 10 })
    , minefields = List.range 1 100 |> List.map (\i -> { x = place i 10, y = place i 11, radius = 20 + place i 12 / 30 })
    }


{-| A number that looks random, always the same for the same arguments.
-}
place : Int -> Int -> Float
place i salt =
    let
        value =
            sin (toFloat i * 12.9898 + toFloat salt * 78.233) * 43758.5453
    in
    (value - toFloat (floor value)) * worldSize



-- UPDATE


type alias Model =
    { size : { width : Int, height : Int }
    , world : World
    , stage : Int
    , frame : Int
    , deltas : List Float
    , results : List String
    }


type Msg
    = Frame Float


type alias View =
    { scale : Float, x : Float, y : Float }


type Layer
    = Areas
    | Routes
    | Icons
    | Labels


type alias Stage =
    { name : String
    , position : Int -> View
    , layers : View -> List Layer

    -- Draw again after this number of frames. In between, the last image is moved and scaled.
    , keep : Int
    }


stages : List Stage
stages =
    [ Stage "whole map, areas only" around (always [ Areas ]) 1
    , Stage "whole map, routes only" around (always [ Routes ]) 1
    , Stage "whole map, icons only" around (always [ Icons ]) 1
    , Stage "whole map, labels only" around (always [ Labels ]) 1
    , Stage "whole map, everything" around (always everything) 1
    , Stage "whole map, labels when close" around labelsWhenClose 1
    , Stage "zooming, labels when close" zooming labelsWhenClose 1
    , Stage "close, everything" (\frame -> { scale = 3, x = -2000 + 5 * toFloat frame, y = -2000 }) (always everything) 1
    , Stage "IMAGE MOVED, whole map, drawn once" around labelsWhenClose 100000
    , Stage "IMAGE MOVED, whole map, drawn every 30 frames" around labelsWhenClose 30
    , Stage "IMAGE MOVED, zooming, drawn every 30 frames" zooming labelsWhenClose 30
    ]


everything : List Layer
everything =
    [ Areas, Routes, Icons, Labels ]


{-| When the whole map is visible, thousands of labels cover each other and cannot be read.
-}
labelsWhenClose : View -> List Layer
labelsWhenClose position =
    if position.scale < 1.2 then
        [ Areas, Routes, Icons ]

    else
        everything


around : Int -> View
around frame =
    { scale = 0.5, x = 40 * sin (toFloat frame / 20), y = 40 * cos (toFloat frame / 20) }


zooming : Int -> View
zooming frame =
    let
        scale =
            0.5 + 1.5 * (1 - cos (toFloat frame / 40))
    in
    { scale = scale, x = 500 - 1000 * scale, y = 400 - 1000 * scale }


warmUp : Int
warmUp =
    10


{-| Stages stop after some time and not some frames, or slow browsers would need minutes.
-}
stageMilliseconds : Float
stageMilliseconds =
    3000


update : Msg -> Model -> Model
update (Frame delta) model =
    if model.frame < warmUp then
        { model | frame = model.frame + 1 }

    else if List.sum model.deltas < stageMilliseconds then
        { model | frame = model.frame + 1, deltas = delta :: model.deltas }

    else
        { model
            | stage = model.stage + 1
            , frame = 0
            , deltas = []
            , results = model.results ++ [ summary model ]
        }


summary : Model -> String
summary model =
    let
        sorted =
            List.sort model.deltas

        at share =
            sorted |> List.drop (floor (share * toFloat (List.length sorted - 1))) |> List.head |> Maybe.withDefault 0

        mean =
            List.sum sorted / toFloat (List.length sorted)

        name =
            stages |> List.drop model.stage |> List.head |> Maybe.map .name |> Maybe.withDefault "?"
    in
    name
        ++ ": "
        ++ round1 (1000 / mean)
        ++ " fps, frame ms: median "
        ++ round1 (at 0.5)
        ++ ", 95% "
        ++ round1 (at 0.95)
        ++ ", worst "
        ++ round1 (at 1)


round1 : Float -> String
round1 value =
    String.fromFloat (toFloat (round (value * 10)) / 10)



-- VIEW


view : Model -> Html Msg
view model =
    case stages |> List.drop model.stage |> List.head of
        Just stage ->
            let
                drawnFrame =
                    model.frame - modBy stage.keep model.frame

                drawn =
                    stage.position drawnFrame

                now =
                    stage.position model.frame

                scale =
                    now.scale / drawn.scale

                translate offset =
                    String.fromFloat offset ++ "px"
            in
            div [ style "overflow" "hidden", style "height" "100vh" ]
                [ div
                    [ style "transform-origin" "0 0"
                    , style "will-change" "transform"
                    , style "transform"
                        ("translate("
                            ++ translate (now.x - drawn.x * scale)
                            ++ ","
                            ++ translate (now.y - drawn.y * scale)
                            ++ ") scale("
                            ++ String.fromFloat scale
                            ++ ")"
                        )
                    ]
                    [ Html.Lazy.lazy4 viewDrawn model.size model.world model.stage drawnFrame ]
                ]

        Nothing ->
            pre [ id "results" ] [ text (String.join "\n" model.results) ]


{-| The canvas of a frame. Lazy: nothing is computed while the arguments stay the same.

It is larger than the window when its image is moved, so that the borders do not stay empty.

-}
viewDrawn : { width : Int, height : Int } -> World -> Int -> Int -> Html Msg
viewDrawn size shown stageNumber frame =
    case stages |> List.drop stageNumber |> List.head of
        Just stage ->
            let
                position =
                    stage.position frame

                margin =
                    if stage.keep > 1 then
                        200

                    else
                        0

                larger =
                    { width = size.width + 2 * margin, height = size.height + 2 * margin }
            in
            div [ style "margin" ("-" ++ String.fromInt margin ++ "px"), style "position" "absolute" ]
                [ Canvas.toHtml ( larger.width, larger.height )
                    []
                    (draw larger
                        { position | x = position.x + toFloat margin, y = position.y + toFloat margin }
                        (stage.layers position)
                        shown
                    )
                ]

        Nothing ->
            text ""


draw : { width : Int, height : Int } -> View -> List Layer -> World -> List Renderable
draw size position layers { planets, fleets, scanners, minefields } =
    let
        ( width, height ) =
            ( toFloat size.width, toFloat size.height )

        project : Float -> Float -> Point
        project x y =
            ( x * position.scale + position.x, y * position.scale + position.y )

        visible margin item =
            let
                ( x, y ) =
                    project item.x item.y
            in
            x > -margin && y > -margin && x < width + margin && y < height + margin

        seenPlanets =
            List.filter (visible 60) planets

        seenFleets =
            List.filter (visible 60) fleets

        circles radius =
            List.map (\item -> Canvas.circle (project item.x item.y) (radius item))

        drawLayer layer =
            case layer of
                Areas ->
                    [ Canvas.shapes [ fill (Color.rgb 0.5 0 0) ] (circles (\s -> s.range * position.scale) (List.filter (visible 1000) scanners))
                    , Canvas.shapes [ fill (Color.rgb 0.4 0.4 0) ] (circles (\s -> s.range * position.scale / 2) (List.filter (visible 1000) scanners))
                    , Canvas.shapes [ fill Color.blue, alpha 0.3 ] (circles (\m -> m.radius * position.scale) (List.filter (visible 600) minefields))
                    ]

                Routes ->
                    [ Canvas.shapes [ stroke (Color.rgb 0.3 0.3 1), lineWidth 1.5, lineDash [ 6, 3 ] ]
                        (List.map (\f -> Canvas.path (project f.x f.y) [ Canvas.lineTo (project f.toX f.toY) ]) seenFleets)
                    ]

                Icons ->
                    List.concatMap
                        (\( owner, color ) ->
                            [ Canvas.shapes [ fill color ]
                                (circles (always 4) (List.filter (\p -> p.owner == owner) seenPlanets))
                            , Canvas.shapes [ fill color ]
                                (seenFleets
                                    |> List.filter (\f -> f.owner == owner)
                                    |> List.map (\f -> triangle (project f.x f.y))
                                )
                            ]
                        )
                        colors
                        ++ [ Canvas.shapes [ stroke Color.white ] (circles (always 7) seenPlanets) ]

                Labels ->
                    List.map (\p -> label (project p.x p.y) p.name) seenPlanets
                        ++ List.map (\f -> label (project f.x f.y) f.ships) seenFleets
    in
    Canvas.shapes [ fill Color.black ] [ Canvas.rect ( 0, 0 ) width height ]
        :: List.concatMap drawLayer layers


triangle : Point -> Canvas.Shape
triangle ( x, y ) =
    Canvas.path ( x, y - 5 ) [ Canvas.lineTo ( x + 4, y + 4 ), Canvas.lineTo ( x - 4, y + 4 ) ]


label : Point -> String -> Renderable
label ( x, y ) =
    Canvas.text [ fill Color.white, Text.font { size = 11, family = "Arial, sans-serif" }, Text.align Text.Center ] ( x, y + 18 )


colors : List ( Int, Color )
colors =
    [ Color.green, Color.red, Color.yellow, Color.lightBlue, Color.orange, Color.purple ]
        |> List.indexedMap Tuple.pair
