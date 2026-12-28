module MapMode exposing (MapMode(..), button)

{-| What a click on the map does. The keys Shift, Ctrl and Alt do the same for one click, but a touch screen has none.
-}

import Html exposing (Html, text)
import Html.Attributes exposing (attribute, class, classList)
import Html.Events exposing (onClick)


type MapMode
    = Select
    | AddWaypoints
    | ChooseDestination
    | ChooseRoute


{-| Starts this mode, and ends it with another click.
-}
button : (MapMode -> msg) -> MapMode -> MapMode -> String -> Html msg
button setMode now mode title =
    Html.button
        [ class "grow btn btn-xs pointer-coarse:btn-sm"
        , classList [ ( "btn-primary", now == mode ) ]
        , attribute "aria-pressed"
            (if now == mode then
                "true"

             else
                "false"
            )
        , onClick
            (setMode
                (if now == mode then
                    Select

                 else
                    mode
                )
            )
        ]
        [ text title ]
