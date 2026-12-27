module Rename exposing (view)

{-| A dialog that asks a new name (RenameDlg in ship2ui.c of the original).
-}

import Dialog
import Html exposing (Html, input, label, text)
import Html.Attributes exposing (class, maxlength, type_, value)
import Html.Events exposing (keyCode, on, onInput)
import Json.Decode as Decode


type alias Config msg =
    { title : String
    , change : String -> msg
    , ok : msg
    , cancel : msg
    }


{-| The length is that of the dialog of the original. Something must have a name.
-}
view : Config msg -> String -> Html msg
view { title, change, ok, cancel } name =
    let
        accept =
            if String.isEmpty (String.trim name) then
                Nothing

            else
                Just ok

        onEnter =
            keyCode
                |> Decode.andThen
                    (\key ->
                        case ( key, accept ) of
                            ( 13, Just msg ) ->
                                Decode.succeed msg

                            _ ->
                                Decode.fail "not Enter"
                    )
    in
    Dialog.view { title = title, cancel = cancel }
        [ label [ class "flex flex-wrap gap-2 items-center" ]
            [ text "New Name:"
            , input [ type_ "text", class "input input-sm grow", maxlength 31, value name, onInput change, on "keydown" onEnter ] []
            ]
        , Dialog.buttons { ok = accept, cancel = cancel }
        ]
