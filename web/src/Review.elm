module Review exposing (view)

{-| The orders of this year, before the player sends them, and after.
-}

import Dialog
import Html exposing (Html, button, div, h3, li, p, text, ul)
import Html.Attributes exposing (attribute, class, disabled, type_)
import Html.Events exposing (onClick)
import Order exposing (Order)
import Turn exposing (Turn)
import Warnings


{-| `submit` is Nothing when the host cannot send orders, or when they already are: `change` is then there instead.
`sending` is true until the server answers. `replaces` is true when the server already has orders for this year.
-}
view : { close : msg, undo : Maybe msg, submit : Maybe msg, change : Maybe msg, sending : Bool, submitted : Bool, replaces : Bool, problem : Maybe String } -> { received : Turn, turn : Turn } -> List Order -> Html msg
view { close, undo, submit, change, sending, submitted, replaces, problem } ({ turn } as turns) orders =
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
            ul [ class "bg-base-100 max-h-96 overflow-y-auto p-2 flex flex-col gap-2" ] (Order.describeAll turns orders |> List.map viewSubject)
        , if submitted then
            text ""

          else
            viewWarnings (Warnings.all turn)
        , case problem of
            Just message ->
                p [ class "alert alert-error", attribute "role" "alert" ] [ text message ]

            Nothing ->
                text ""
        , if submitted then
            p [] [ text "Your turn has been submitted." ]

          else if submit /= Nothing then
            p []
                [ text
                    (if replaces then
                        "These orders will replace those that you already submitted."

                     else
                        "Orders can be changed until the turn is generated."
                    )
                ]

          else
            text ""
        , div [ class "flex flex-wrap justify-end gap-2" ]
            [ optional [] "Undo" undo
            , optional [] "Change Orders" change
            , optional [ class "btn-primary" ] "Submit Turn" submit
            , action [] "Done" close
            ]
        ]


viewWarnings : List ( String, List String ) -> Html msg
viewWarnings warnings =
    if List.isEmpty warnings then
        text ""

    else
        div [ class "flex flex-col gap-1" ]
            [ h3 [ class "font-bold text-red-400" ] [ text ("Warnings (" ++ String.fromInt (List.length warnings) ++ ")") ]
            , ul [ class "bg-base-100 max-h-48 overflow-y-auto p-2 flex flex-col gap-2", attribute "aria-label" "Warnings" ] (List.map viewSubject warnings)
            ]


viewSubject : ( String, List String ) -> Html msg
viewSubject ( subject, details ) =
    li [] (p [ class "font-bold" ] [ text subject ] :: List.map (\detail -> p [ class "opacity-70 pl-4 whitespace-pre-line break-words" ] [ text detail ]) details)
