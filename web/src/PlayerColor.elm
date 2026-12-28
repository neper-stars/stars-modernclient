module PlayerColor exposing (Style, css, of_, toColor)

{-| The color of each player, on the map and in the scores.
-}

import Color exposing (Color)
import Turn exposing (Turn)


{-| Past the last color, the lines are dashed.
-}
type alias Style =
    { red : Int, green : Int, blue : Int, dashed : Bool }


{-| Colors that people who do not see all of them can tell apart, in this order on this background.
-}
colors : List ( Int, Int, Int )
colors =
    [ ( 51, 140, 237 ), ( 231, 102, 36 ), ( 0, 168, 136 ), ( 210, 142, 5 ), ( 226, 77, 139 ), ( 10, 172, 35 ), ( 152, 135, 239 ), ( 235, 98, 99 ) ]


{-| The player is white, as in the original. The others always keep their color.
-}
of_ : Turn -> Int -> Style
of_ turn player =
    if player == turn.player then
        { red = 255, green = 255, blue = 255, dashed = False }

    else
        let
            rank =
                turn.players |> List.filter (\{ id } -> id /= turn.player && id < player) |> List.length

            ( red, green, blue ) =
                colors |> List.drop (modBy (List.length colors) rank) |> List.head |> Maybe.withDefault ( 255, 255, 255 )
        in
        { red = red, green = green, blue = blue, dashed = rank >= List.length colors }


toColor : Style -> Color
toColor { red, green, blue } =
    Color.rgb255 red green blue


css : Style -> String
css { red, green, blue } =
    "rgb(" ++ String.join " " (List.map String.fromInt [ red, green, blue ]) ++ ")"
