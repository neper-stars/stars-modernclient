module Exchange exposing (Line, Side, grid, heads, view)

{-| The lines of a dialog where two sides exchange something, cargo or ships: the arrows are in the middle, and the player can
drag in the gauges, from nothing on the left to all that fits on the right (DrawXferDlg in shipui.c of the original).
-}

import Format exposing (number)
import Html exposing (Attribute, Html, button, div, span, text)
import Html.Attributes exposing (attribute, class, disabled, title, type_)
import Html.Events exposing (on)
import Json.Decode as Decode
import Pane


{-| `now` is what the left side gets, negative for what it gives, from `least` to `most`. `text` and `fill` are colors. With
`showsRoom`, the gauges say how much fits too.
-}
type alias Line =
    { name : String
    , text : String
    , fill : String
    , unit : String
    , showsRoom : Bool
    , left : Side
    , right : Side
    , now : Int
    , least : Int
    , most : Int
    }


{-| Before the exchange. Without `room`, there is no gauge, only the amount.
-}
type alias Side =
    { name : String
    , has : Int
    , room : Maybe Int
    }


{-| Each line has the 5 cells of `view`.
-}
grid : List (Html msg) -> Html msg
grid =
    div [ class "grid gap-x-2 gap-y-1 items-center grid-cols-[auto_1fr_auto_auto_1fr]" ]


{-| The names of the two sides.
-}
heads : String -> String -> List (Html msg)
heads left right =
    let
        head name =
            div [ class "font-bold text-center" ] [ text name ]
    in
    [ span [] [], head left, span [] [], span [] [], head right ]


{-| The new `now` can be too much. Each key makes the steps of the buttons larger, as in the original.
-}
view : (Int -> msg) -> Line -> List (Html msg)
view set line =
    let
        { name, now, least, most } =
            line

        arrow label sign useless =
            button
                [ type_ "button"
                , class "btn btn-sm px-2"
                , disabled useless
                , attribute "aria-label" (label ++ " " ++ name)
                , title "Shift-click: 10, Ctrl-click: 100"

                -- Command is the Ctrl of a Mac, where Ctrl makes a right click
                , on "click"
                    (Decode.map3 (\shift ctrl meta -> set (now + sign * step shift (ctrl || meta)))
                        (Decode.field "shiftKey" Decode.bool)
                        (Decode.field "ctrlKey" Decode.bool)
                        (Decode.field "metaKey" Decode.bool)
                    )
                ]
                [ text label ]
    in
    [ span [ class line.text ] [ text name ]
    , viewSide line (\amount -> set (amount - line.left.has)) (line.left.has + now) line.left
    , arrow "<-" 1 (now >= most)
    , arrow "->" -1 (now <= least)
    , viewSide line (\amount -> set (line.right.has - amount)) (line.right.has - now) line.right
    ]


viewSide : Line -> (Int -> msg) -> Int -> Side -> Html msg
viewSide line set amount side =
    let
        label =
            number amount
                ++ (case ( side.room, line.showsRoom ) of
                        ( Just room, True ) ->
                            " of " ++ number room

                        _ ->
                            ""
                   )
                ++ line.unit

        name =
            line.name ++ " of " ++ side.name
    in
    case side.room of
        Just room ->
            Pane.slider { name = name, bars = [ { color = line.fill, amount = amount } ], most = room, now = amount, label = label, disabled = line.least == line.most } set []

        Nothing ->
            div [ class "text-center tabular-nums", attribute "aria-label" name ] [ text label ]


step : Bool -> Bool -> Int
step shift ctrl =
    case ( shift, ctrl ) of
        ( True, True ) ->
            1000

        ( False, True ) ->
            100

        ( True, False ) ->
            10

        ( False, False ) ->
            1
