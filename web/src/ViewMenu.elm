module ViewMenu exposing (view)

{-| The menu View of the original: what is on the screen.
-}

import Html exposing (Html, button, div, fieldset, input, label, legend, text)
import Html.Attributes exposing (attribute, checked, class, id, name, style, type_)
import Html.Events exposing (on, onCheck, onClick)
import Json.Decode as Decode
import Layout exposing (Layout)


{-| The browser opens and closes it. `layout` is the present one, also when the player did not choose any.
-}
view : { arrange : Layout.Arrangement -> msg, find : msg } -> Layout -> Layout.Arrangement -> Html msg
view { arrange, find } layout arrangement =
    let
        toolbar shown =
            arrange { arrangement | toolbar = shown }

        choice ( one, title ) =
            label [ class line ]
                [ input [ type_ "radio", name "layout", class "radio radio-xs pointer-coarse:radio-md", checked (one == layout), on "change" (Decode.succeed (arrange (Layout.choose one arrangement))) ] []
                , text title
                ]
    in
    div []
        [ button [ type_ "button", class "btn btn-sm", attribute "popovertarget" "view-menu", style "anchor-name" "--view-menu" ] [ text "View ▾" ]
        , div
            [ class "dropdown rounded-box bg-base-300 p-3 shadow-lg text-sm"
            , id "view-menu"
            , attribute "popover" "auto"
            , style "position-anchor" "--view-menu"
            , attribute "role" "group"
            , attribute "aria-label" "View"
            ]
            [ label [ class line ] [ input [ type_ "checkbox", class "checkbox checkbox-xs pointer-coarse:checkbox-md", checked arrangement.toolbar, onCheck toolbar ] [], text "Toolbar" ]
            , fieldset [ class "mt-2 max-md:hidden" ]
                (legend [ class "font-bold opacity-70" ] [ text "Window Layout" ] :: List.map choice Layout.layouts)
            , button [ type_ "button", class "btn btn-sm mt-2 w-full", attribute "popovertarget" "view-menu", attribute "popovertargetaction" "hide", onClick find ] [ text "Find..." ]
            ]
        ]


line : String
line =
    "flex items-center gap-2 py-1 cursor-pointer"
