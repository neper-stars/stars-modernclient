module Map.Viewport exposing (Place, Size, Viewport, at, center, centerWithin, contains, covers, fit, fromScreen, moveBy, pinch, place, toScreen, transform, zoomAt)

{-| Which part of the map is on the screen.
-}

import Turn exposing (Point)


{-| `scale` is in pixels per light-year. `x` and `y` are where the point (0, 0) of the map is on the
screen.
-}
type alias Viewport =
    { scale : Float
    , x : Float
    , y : Float
    }


type alias Size =
    { width : Float, height : Float }


{-| On the map `y` grows towards the top, on the screen towards the bottom.
-}
toScreen : Viewport -> Point -> ( Float, Float )
toScreen { scale, x, y } point =
    ( x + toFloat point.x * scale, y - toFloat point.y * scale )


fromScreen : Viewport -> ( Float, Float ) -> Point
fromScreen { scale, x, y } ( px, py ) =
    { x = round ((px - x) / scale), y = round ((y - py) / scale) }


moveBy : Float -> Float -> Viewport -> Viewport
moveBy dx dy viewport =
    { viewport | x = viewport.x + dx, y = viewport.y + dy }


{-| What is under this point of the screen stays there.
-}
zoomAt : ( Float, Float ) -> Float -> Viewport -> Viewport
zoomAt ( px, py ) factor viewport =
    let
        scale =
            clamp 0.1 20 (viewport.scale * factor)

        ratio =
            scale / viewport.scale
    in
    { scale = scale
    , x = px + (viewport.x - px) * ratio
    , y = py + (viewport.y - py) * ratio
    }


{-| Two fingers move from the first places to the second ones, and what was under them stays there.
-}
pinch : ( ( Float, Float ), ( Float, Float ) ) -> ( ( Float, Float ), ( Float, Float ) ) -> Viewport -> Viewport
pinch from to viewport =
    let
        middle ( ( x1, y1 ), ( x2, y2 ) ) =
            ( (x1 + x2) / 2, (y1 + y2) / 2 )

        -- Fingers that touch each other must not zoom without limit
        distance ( ( x1, y1 ), ( x2, y2 ) ) =
            max 10 (sqrt ((x1 - x2) ^ 2 + (y1 - y2) ^ 2))

        ( fromX, fromY ) =
            middle from

        ( toX, toY ) =
            middle to
    in
    viewport
        |> moveBy (toX - fromX) (toY - fromY)
        |> zoomAt ( toX, toY ) (distance to / distance from)


{-| Is this point on the screen?
-}
contains : Size -> Viewport -> Point -> Bool
contains size viewport point =
    let
        ( x, y ) =
            toScreen viewport point
    in
    x >= 0 && y >= 0 && x <= size.width && y <= size.height


center : Size -> Point -> Viewport -> Viewport
center size point viewport =
    let
        ( x, y ) =
            toScreen viewport point
    in
    moveBy (size.width / 2 - x) (size.height / 2 - y) viewport


{-| The same, but as the original it does not go beyond the borders of the map: what is around these points, that are the
planets. A map smaller than the screen stays where it is.
-}
centerWithin : List Point -> Size -> Point -> Viewport -> Viewport
centerWithin points size point viewport =
    let
        centered =
            center size point viewport

        border =
            40

        -- How far to go back, for the first and the last place of the points on the screen
        back length now places =
            let
                first =
                    Maybe.withDefault 0 (List.minimum places) - border

                last =
                    Maybe.withDefault 0 (List.maximum places) + border
            in
            if last - first <= length then
                if first - now >= 0 && last - now <= length then
                    -now

                else
                    (length - first - last) / 2

            else if first > 0 then
                -first

            else if last < length then
                length - last

            else
                0

        shown =
            List.map (toScreen centered) points
    in
    if List.isEmpty points then
        centered

    else
        moveBy
            (back size.width (centered.x - viewport.x) (List.map Tuple.first shown))
            (back size.height (centered.y - viewport.y) (List.map Tuple.second shown))
            centered


{-| What is in the middle of the screen, in light-years: it does not depend on the size of the screen.
-}
type alias Place =
    { x : Float
    , y : Float
    , scale : Float
    }


place : Size -> Viewport -> Place
place size { x, y, scale } =
    { x = (size.width / 2 - x) / scale
    , y = (y - size.height / 2) / scale
    , scale = scale
    }


at : Size -> Place -> Viewport
at size wanted =
    let
        scale =
            clamp 0.1 20 wanted.scale
    in
    { scale = scale
    , x = size.width / 2 - wanted.x * scale
    , y = size.height / 2 + wanted.y * scale
    }


{-| Shows all these points.
-}
fit : Size -> List Point -> Viewport
fit size points =
    let
        range get =
            ( points |> List.map get |> List.minimum |> Maybe.withDefault 1000 |> toFloat
            , points |> List.map get |> List.maximum |> Maybe.withDefault 1400 |> toFloat
            )

        ( left, right ) =
            range .x

        ( bottom, top ) =
            range .y

        border =
            40

        scale =
            min
                ((size.width - 2 * border) / max 1 (right - left))
                ((size.height - 2 * border) / max 1 (top - bottom))
                |> clamp 0.1 20
    in
    { scale = scale
    , x = size.width / 2 - scale * (left + right) / 2
    , y = size.height / 2 + scale * (bottom + top) / 2
    }


{-| How to move and scale an image drawn for the first viewport, so that it looks like the second one.
-}
transform : Viewport -> Viewport -> { x : Float, y : Float, scale : Float }
transform drawn now =
    let
        scale =
            now.scale / drawn.scale
    in
    { scale = scale
    , x = now.x - drawn.x * scale
    , y = now.y - drawn.y * scale
    }


{-| Does an image drawn for the first viewport, with a margin around the screen, still fill the screen
of the second one, without being too blurred?
-}
covers : Size -> Float -> Viewport -> Viewport -> Bool
covers size margin drawn now =
    let
        { scale, x, y } =
            transform drawn now
    in
    (x - margin * scale <= 0)
        && (y - margin * scale <= 0)
        && (x + (size.width + margin) * scale >= size.width)
        && (y + (size.height + margin) * scale >= size.height)
        && (scale < 3)
