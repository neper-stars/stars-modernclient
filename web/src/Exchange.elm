module Exchange exposing (view)

{-| One line of a dialog where two sides exchange something: cargo or ships.
-}

import Html exposing (Html, button, input, span, text)
import Html.Attributes as Attributes exposing (attribute, class, disabled, type_, value)
import Html.Events exposing (on, onInput)
import Json.Decode as Decode


{-| `now` is what the left side gets, negative for what it gives, from `least` to `most`. The line has 6 cells of a grid.
-}
type alias Line =
    { name : String
    , color : String
    , left : { name : String, amount : String }
    , right : { name : String, amount : String }
    , now : Int
    , least : Int
    , most : Int
    }


{-| The new `now` can be too much. Each key makes the steps of the buttons larger, as in the original.
-}
view : (Int -> msg) -> Line -> List (Html msg)
view set { name, color, left, right, now, least, most } =
    let
        amount side =
            span [ class "text-right tabular-nums", attribute "aria-label" (name ++ " of " ++ side.name) ] [ text side.amount ]

        arrow label sign useless =
            button
                [ type_ "button"
                , class "btn btn-sm px-2"
                , disabled useless
                , attribute "aria-label" (label ++ " " ++ name)
                , on "click"
                    (Decode.map2 (\shift ctrl -> set (now + sign * step shift ctrl))
                        (Decode.field "shiftKey" Decode.bool)
                        (Decode.field "ctrlKey" Decode.bool)
                    )
                ]
                [ text label ]
    in
    [ span [ class color ] [ text name ]
    , amount left
    , arrow "<-" 1 (now >= most)
    , input
        [ type_ "range"
        , class "range range-sm w-full"
        , attribute "aria-label" name
        , Attributes.min (String.fromInt -most)
        , Attributes.max (String.fromInt -least)
        , value (String.fromInt -now)
        , disabled (least == most)
        , onInput (String.toInt >> Maybe.withDefault -now >> negate >> set)
        ]
        []
    , arrow "->" -1 (now <= least)
    , amount right
    ]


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
