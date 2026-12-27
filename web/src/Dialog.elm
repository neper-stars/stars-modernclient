module Dialog exposing (buttons, view)

{-| A window over the whole page. The page behind it gets no key and no click.
-}

import Html exposing (Html, button, div, h2, text)
import Html.Attributes exposing (attribute, class, disabled, id, tabindex, type_)
import Html.Events exposing (onClick, preventDefaultOn)
import Json.Decode as Decode


{-| Escape cancels. It must have the focus: its id is "dialog".
-}
view : { title : String, cancel : msg } -> List (Html msg) -> Html msg
view { title, cancel } content =
    div [ class "fixed inset-0 z-50 bg-black/60 flex items-center justify-center p-2" ]
        [ div
            [ id "dialog"
            , tabindex -1
            , attribute "role" "dialog"
            , attribute "aria-modal" "true"
            , attribute "aria-label" title
            , class "bg-base-200 w-full max-w-3xl max-h-full overflow-y-auto p-4 flex flex-col gap-3 outline-none"
            , preventDefaultOn "keydown"
                (Decode.field "key" Decode.string
                    |> Decode.andThen
                        (\key ->
                            if key == "Escape" then
                                Decode.succeed ( cancel, True )

                            else
                                Decode.fail "another key"
                        )
                )
            ]
            (h2 [ class "text-lg font-bold" ] [ text title ] :: content)
        ]


{-| `ok` is Nothing when what the player chose is not possible.
-}
buttons : { ok : Maybe msg, cancel : msg } -> Html msg
buttons { ok, cancel } =
    div [ class "flex justify-end gap-2" ]
        [ button [ type_ "button", class "btn btn-sm btn-primary", ok |> Maybe.map onClick |> Maybe.withDefault (disabled True) ] [ text "OK" ]
        , button [ type_ "button", class "btn btn-sm", onClick cancel ] [ text "Cancel" ]
        ]
