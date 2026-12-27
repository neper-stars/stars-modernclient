module Review exposing (view)

{-| The orders of this year, before the player sends them for good.
-}

import Dialog
import Html exposing (Html, button, div, li, p, text, ul)
import Html.Attributes exposing (class, disabled, type_)
import Html.Events exposing (onClick)
import Order exposing (Order)
import Turn exposing (Turn)


{-| `submit` is Nothing when the host cannot send orders, or when they already are. `sending` is true until the server
answers.
-}
view : { close : msg, undo : Maybe msg, submit : Maybe msg, sending : Bool, submitted : Bool, problem : Maybe String } -> Turn -> List Order -> Html msg
view { close, undo, submit, sending, submitted, problem } turn orders =
    let
        action attributes name msg =
            button (type_ "button" :: class "btn btn-sm" :: onClick msg :: disabled sending :: attributes) [ text name ]

        optional attributes name =
            Maybe.map (action attributes name) >> Maybe.withDefault (text "")
    in
    Dialog.view { title = "Orders of the year " ++ String.fromInt turn.year, cancel = close }
        [ if List.isEmpty orders then
            p [ class "opacity-70" ] [ text "You did not change anything this year." ]

          else
            ul [ class "bg-base-100 max-h-96 overflow-y-auto p-2 flex flex-col gap-2" ] (List.map (Order.describe turn >> viewOrder) orders)
        , case problem of
            Just message ->
                p [ class "alert alert-error", Html.Attributes.attribute "role" "alert" ] [ text message ]

            Nothing ->
                text ""
        , if submitted then
            p [] [ text "Your turn has been submitted." ]

          else if submit /= Nothing then
            p [] [ text "Orders cannot be changed after the turn is submitted." ]

          else
            text ""
        , div [ class "flex flex-wrap justify-end gap-2" ]
            [ optional [] "Undo" undo
            , optional [ class "btn-primary" ] "Submit Turn" submit
            , action [] "Done" close
            ]
        ]


viewOrder : ( String, List String ) -> Html msg
viewOrder ( subject, details ) =
    li [] (p [ class "font-bold" ] [ text subject ] :: List.map (\detail -> p [ class "opacity-70 pl-4" ] [ text detail ]) details)
