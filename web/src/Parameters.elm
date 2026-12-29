module Parameters exposing (view)

{-| The dialog "View Game Parameters" of the original: what was chosen when the game was created. The rules are shown by the
same module as in astrum.
-}

import Dialog
import Html exposing (Html, button, div, text)
import Html.Attributes exposing (class, type_)
import Html.Events exposing (onClick)
import Pane
import Turn exposing (Turn)
import View.Rules


{-| `none` does nothing: the rules can only be read.
-}
view : { close : msg, none : msg } -> Turn -> Html msg
view { close, none } turn =
    Dialog.view { title = "View Game Parameters", cancel = close }
        [ Pane.rows [ ( "Game Name:", turn.game ) ]
        , View.Rules.view { editable = False, change = always none } turn.rules
        , div [ class "flex justify-end" ] [ button [ type_ "button", class "btn btn-sm", onClick close ] [ text "Close" ] ]
        ]
