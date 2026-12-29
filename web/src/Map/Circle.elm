module Map.Circle exposing (Circle, colors, decoder, encode, init, nearest, view, viewCenter)

{-| The circles that the player draws on the map with the compass. They stay where they were drawn.
-}

import Format
import Html exposing (Html)
import Html.Attributes exposing (style)
import Json.Decode as Decode exposing (Decoder)
import Json.Encode as Encode
import Map.Viewport as Viewport exposing (Viewport)
import Svg
import Svg.Attributes
import Turn exposing (Point)


{-| `end` is where the player put the other end of the radius. `color` is one of the names of `colors`.
-}
type alias Circle =
    { center : Point
    , end : Point
    , name : String
    , color : String
    }


init : Point -> Point -> Circle
init center end =
    { center = center, end = end, name = "", color = "White" }


colors : List ( String, String )
colors =
    [ ( "White", "#ffffff" )
    , ( "Yellow", "#ffd92e" )
    , ( "Orange", "#ff9130" )
    , ( "Red", "#ff5c5c" )
    , ( "Pink", "#ff70d0" )
    , ( "Purple", "#b292ff" )
    , ( "Blue", "#55b4ff" )
    , ( "Green", "#45e07a" )
    ]


css : String -> String
css color =
    colors |> List.filter (Tuple.first >> (==) color) |> List.head |> Maybe.map Tuple.second |> Maybe.withDefault "#ffffff"


{-| The circle whose line or radius is the nearest to this place of the screen: its rank, and how far it is.
-}
nearest : Viewport -> ( Float, Float ) -> List Circle -> Maybe ( Int, Float )
nearest viewport at circles =
    let
        away { center, end } =
            let
                ( middle, other ) =
                    ( Viewport.toScreen viewport center, Viewport.toScreen viewport end )
            in
            min (abs (distance at middle - distance middle other)) (toSegment at middle other)
    in
    circles
        |> List.indexedMap (\index circle -> ( index, away circle ))
        |> List.sortBy Tuple.second
        |> List.head


distance : ( Float, Float ) -> ( Float, Float ) -> Float
distance ( x1, y1 ) ( x2, y2 ) =
    sqrt ((x1 - x2) ^ 2 + (y1 - y2) ^ 2)


toSegment : ( Float, Float ) -> ( Float, Float ) -> ( Float, Float ) -> Float
toSegment (( x, y ) as at) (( x1, y1 ) as from) (( x2, y2 ) as to) =
    let
        along =
            clamp 0 1 (((x - x1) * (x2 - x1) + (y - y1) * (y2 - y1)) / max 0.001 (distance from to ^ 2))
    in
    distance at ( x1 + along * (x2 - x1), y1 + along * (y2 - y1) )


{-| Next to the center, the length of the radius is on one side of its line, and the name on the other one.
-}
view : Viewport -> Bool -> Circle -> Html msg
view viewport isChosen { center, end, name, color } =
    let
        ( x1, y1 ) =
            Viewport.toScreen viewport center

        ( x2, y2 ) =
            Viewport.toScreen viewport end

        angle =
            atan2 (y2 - y1) (x2 - x1) * 180 / pi

        -- The text follows the radius, but is never upside down
        ( turned, side, anchor ) =
            if abs angle > 90 then
                ( angle + 180, -1, "end" )

            else
                ( angle, 1, "start" )

        width =
            if isChosen then
                "2.5"

            else
                "1"

        label below content =
            Svg.text_
                [ Svg.Attributes.x (String.fromFloat (x1 + side * 12))
                , Svg.Attributes.y (String.fromFloat (y1 + below))
                , Svg.Attributes.transform ("rotate(" ++ String.join " " (List.map String.fromFloat [ turned, x1, y1 ]) ++ ")")
                , Svg.Attributes.textAnchor anchor
                , Svg.Attributes.fontSize "13"
                , Svg.Attributes.fill (css color)
                , Svg.Attributes.stroke "#000"
                , Svg.Attributes.strokeWidth "3"
                , style "paint-order" "stroke"
                ]
                [ Svg.text content ]
    in
    Svg.g []
        [ viewCenter viewport color center
        , Svg.circle
            [ Svg.Attributes.cx (String.fromFloat x1)
            , Svg.Attributes.cy (String.fromFloat y1)
            , Svg.Attributes.r (String.fromFloat (distance ( x1, y1 ) ( x2, y2 )))
            , Svg.Attributes.fill (css color)
            , Svg.Attributes.fillOpacity "0.06"
            , Svg.Attributes.stroke (css color)
            , Svg.Attributes.strokeWidth width
            ]
            []
        , Svg.line
            [ Svg.Attributes.x1 (String.fromFloat x1)
            , Svg.Attributes.y1 (String.fromFloat y1)
            , Svg.Attributes.x2 (String.fromFloat x2)
            , Svg.Attributes.y2 (String.fromFloat y2)
            , Svg.Attributes.stroke (css color)
            , Svg.Attributes.strokeWidth width
            ]
            []
        , label -6 (Format.exactDistance center end ++ " l.y.")
        , label 16 name
        ]


viewCenter : Viewport -> String -> Point -> Html msg
viewCenter viewport color center =
    let
        ( x, y ) =
            Viewport.toScreen viewport center
    in
    Svg.circle [ Svg.Attributes.cx (String.fromFloat x), Svg.Attributes.cy (String.fromFloat y), Svg.Attributes.r "3", Svg.Attributes.fill (css color) ] []


encode : Circle -> Encode.Value
encode { center, end, name, color } =
    let
        point { x, y } =
            Encode.object [ ( "x", Encode.int x ), ( "y", Encode.int y ) ]
    in
    Encode.object [ ( "center", point center ), ( "end", point end ), ( "name", Encode.string name ), ( "color", Encode.string color ) ]


{-| An unknown color is drawn in white.
-}
decoder : Decoder Circle
decoder =
    let
        point =
            Decode.map2 (\x y -> { x = x, y = y }) (Decode.field "x" Decode.int) (Decode.field "y" Decode.int)
    in
    Decode.map4 Circle
        (Decode.field "center" point)
        (Decode.field "end" point)
        (Decode.field "name" Decode.string)
        (Decode.field "color" Decode.string)
