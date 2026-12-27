module Dialog exposing (Question, ask, buttons, escape, view)

{-| A window over the whole page. The page behind it gets no key and no click.
-}

import Browser.Events
import Html exposing (Html, button, div, h2, p, text)
import Html.Attributes exposing (attribute, class, disabled, id, tabindex, type_)
import Html.Events exposing (onClick, preventDefaultOn)
import Json.Decode as Decode exposing (Decoder)


{-| Escape cancels. It must have the focus: its id is "dialog". See `escape` too.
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
                (escapeKey ( cancel, True ))
            ]
            (h2 [ class "text-lg font-bold" ] [ text title ] :: content)
        ]


{-| For when the dialog has lost the focus: its button was disabled, or the player clicked next to it.
-}
escape : msg -> Sub msg
escape cancel =
    Decode.at [ "target", "tagName" ] Decode.string
        |> Decode.andThen
            (\tag ->
                if tag == "BODY" then
                    escapeKey cancel

                else
                    Decode.fail "the dialog has the focus"
            )
        |> Browser.Events.onKeyDown


escapeKey : a -> Decoder a
escapeKey answer =
    Decode.field "key" Decode.string
        |> Decode.andThen
            (\key ->
                if key == "Escape" then
                    Decode.succeed answer

                else
                    Decode.fail "another key"
            )


{-| What the player confirms before something that they could regret.
-}
type alias Question msg =
    { title : String
    , question : String
    , yes : msg
    }


ask : { answer : msg -> msg, no : msg } -> Question msg -> Html msg
ask { answer, no } { title, question, yes } =
    view { title = title, cancel = no }
        [ p [] [ text question ]
        , div [ class "flex justify-end gap-2" ]
            [ button [ type_ "button", class "btn btn-sm btn-primary", onClick (answer yes) ] [ text "Yes" ]
            , button [ type_ "button", class "btn btn-sm", onClick no ] [ text "No" ]
            ]
        ]


{-| `ok` is Nothing when what the player chose is not possible.
-}
buttons : { ok : Maybe msg, cancel : msg } -> Html msg
buttons { ok, cancel } =
    div [ class "flex justify-end gap-2" ]
        [ button [ type_ "button", class "btn btn-sm btn-primary", ok |> Maybe.map onClick |> Maybe.withDefault (disabled True) ] [ text "OK" ]
        , button [ type_ "button", class "btn btn-sm", onClick cancel ] [ text "Cancel" ]
        ]
