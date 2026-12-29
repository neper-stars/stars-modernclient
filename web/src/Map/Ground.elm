module Map.Ground exposing (dots, view)

{-| What is under the image of the map: the areas of the scanners and the minefields. As in the original, a minefield is made
of small dots, with a pattern for each kind of mines, so that what it covers can be seen, and other minefields too.

The browser repeats a tile of 8 pixels: a canvas would need a drawing for each dot, more than 100,000 of them on a large
screen.

-}

import Html exposing (Html)
import Html.Attributes exposing (attribute)
import Map.Object as Object exposing (Object)
import Map.Viewport as Viewport exposing (Size, Viewport)
import Set
import Svg exposing (Svg)
import Svg.Attributes as Svg
import Turn exposing (Minefield, Point, Relation(..), Turn)


view : Size -> Viewport -> Maybe Object -> Turn -> Html msg
view size viewport selected turn =
    let
        circle style radius { position } =
            let
                ( x, y ) =
                    Viewport.toScreen viewport position

                length =
                    toFloat radius * viewport.scale
            in
            if radius > 0 && x > -length && y > -length && x < size.width + length && y < size.height + length then
                Just (Svg.circle [ Svg.cx (px x), Svg.cy (px y), Svg.r (px length), style ] [])

            else
                Nothing

        area color radius =
            List.filterMap (\scanner -> circle (Svg.fill color) (radius scanner) scanner) turn.scanners

        isSelected { owner, number } =
            case selected of
                Just (Object.Minefield one) ->
                    one.owner == owner && one.number == number

                _ ->
                    False

        -- The selected one is over the others, as in the original
        groups =
            [ { fields = List.filter (isSelected >> not) turn.minefields, colorOf = color_ turn }
            , { fields = List.filter isSelected turn.minefields, colorOf = always "#00ffff" }
            ]
                |> List.concatMap (\{ fields, colorOf } -> together (\field -> { dots = dots field.kind (Turn.relation turn field.owner), color = colorOf field }) fields)
                |> List.indexedMap Tuple.pair

        minefields ( index, ( _, fields ) ) =
            List.filterMap (\field -> circle (Svg.fill ("url(#" ++ patternId index ++ ")")) field.radius field) fields

        place { x, y } =
            ( x, y )

        -- Something shows the center already, and a fleet has nearly the color of its field
        places =
            Set.fromList (List.map (.position >> place) turn.planets ++ List.map (.position >> place) turn.fleets)

        centers =
            turn.minefields
                |> List.filter (\{ position } -> not (Set.member ( position.x, position.y ) places))
                |> List.map (viewCenter viewport (color_ turn))
    in
    Svg.svg
        [ Svg.width (px size.width)
        , Svg.height (px size.height)
        , Svg.class "map-ground absolute top-0 left-0 bg-black"
        , attribute "data-testid" "ground"
        ]
        (Svg.defs [] (List.map (\( index, ( pattern, _ ) ) -> viewPattern viewport index pattern) groups)
            :: List.concat
                [ area "#3c0000" .range
                , area "#383800" .penetrating
                , List.concatMap minefields groups
                , centers
                ]
        )


px : Float -> String
px =
    String.fromFloat


patternId : Int -> String
patternId index =
    "mines-" ++ String.fromInt index


color_ : Turn -> Minefield -> String
color_ turn field =
    if field.detonating then
        "#ff00ff"

    else
        case Turn.relation turn field.owner of
            Self ->
                "#6464ff"

            Friend ->
                "#ffff00"

            _ ->
                "#ff0000"


{-| The items with the same key, in the order of the first ones.
-}
together : (a -> key) -> List a -> List ( key, List a )
together keyOf items =
    case items of
        [] ->
            []

        first :: _ ->
            let
                ( same, others ) =
                    List.partition (\item -> keyOf item == keyOf first) items
            in
            ( keyOf first, same ) :: together keyOf others


type alias Pattern =
    { dots : List ( Int, Int )
    , color : String
    }


{-| The pixels of the tile: dots for standard mines, crosses for heavy ones, strokes for speed bumps. Those of friends and of
the others are elsewhere than ours: no pixel is in two of these patterns, and each minefield is seen where they overlap.
-}
dots : String -> Relation -> List ( Int, Int )
dots kind relation =
    let
        shift =
            case relation of
                Self ->
                    0

                Friend ->
                    2

                _ ->
                    5
    in
    (case kind of
        "Heavy" ->
            [ ( 0, 3 ), ( 7, 3 ), ( 1, 3 ), ( 0, 2 ), ( 0, 4 ) ]

        "Speed Bump" ->
            [ ( 0, 0 ), ( 1, 7 ), ( 4, 4 ), ( 5, 3 ) ]

        _ ->
            [ ( 1, 0 ), ( 5, 2 ), ( 1, 4 ), ( 5, 6 ) ]
    )
        |> List.map (Tuple.mapBoth (\x -> modBy 8 (x + shift)) (\y -> modBy 8 (y + shift)))


{-| It moves with the map, by whole pixels, or the dots are blurred.
-}
viewPattern : Viewport -> Int -> Pattern -> Svg msg
viewPattern viewport index pattern =
    let
        ( left, top ) =
            Viewport.toScreen viewport { x = 0, y = 0 }

        start at =
            String.fromInt (modBy 8 (round at))

        dot ( x, y ) =
            Svg.rect
                [ Svg.x (String.fromInt x)
                , Svg.y (String.fromInt y)
                , Svg.width "1"
                , Svg.height "1"
                ]
                []
    in
    Svg.pattern
        [ Svg.id (patternId index)
        , Svg.patternUnits "userSpaceOnUse"
        , Svg.x (start left)
        , Svg.y (start top)
        , Svg.width "8"
        , Svg.height "8"
        , Svg.fill pattern.color
        , Svg.shapeRendering "crispEdges"
        ]
        (List.map dot pattern.dots)


{-| A small square, where no planet nor fleet shows the center already.
-}
viewCenter : Viewport -> (Minefield -> String) -> Minefield -> Svg msg
viewCenter viewport colorOf field =
    let
        ( x, y ) =
            Viewport.toScreen viewport field.position

        half =
            clamp 1 3 viewport.scale
    in
    Svg.rect [ Svg.x (px (x - half)), Svg.y (px (y - half)), Svg.width (px (2 * half + 1)), Svg.height (px (2 * half + 1)), Svg.fill (colorOf field) ] []
