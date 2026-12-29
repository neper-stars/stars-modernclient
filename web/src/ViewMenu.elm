module ViewMenu exposing (Action(..), view)

{-| The menu View of the original: what is on the screen, and the parameters of the game.
-}

import Dump
import Html exposing (Html, button, div, fieldset, input, label, legend, span, text)
import Html.Attributes exposing (attribute, checked, class, id, name, style, type_)
import Html.Events exposing (onCheck, onClick)
import Layout exposing (Layout)


type Action
    = Arrange Layout.Arrangement
    | ChooseLayout Layout
    | OpenLayout Layout.Saved
    | DeleteLayout String
    | SaveLayout
    | ColorPlayers Bool
    | Zoom Int
    | ShowParameters
    | Print
    | DumpToFile Dump.Kind
    | ShowShortcuts


{-| The browser opens and closes it. `layout` is the present one, also when the player did not choose any.
-}
view : { layout : Layout, arrangement : Layout.Arrangement, playerColors : Bool } -> Html Action
view { layout, arrangement, playerColors } =
    let
        -- The present one can be chosen again: everything goes back to its place
        choice title isNow action =
            label [ class line, class "min-w-0" ]
                [ input [ type_ "radio", name "layout", class "radio radio-xs pointer-coarse:radio-md", checked isNow, onClick action ] []
                , span [ class "truncate max-w-48" ] [ text title ]
                ]

        standard ( one, title ) =
            choice title (arrangement.custom == Nothing && one == layout) (ChooseLayout one)

        custom saved =
            div [ class "flex items-center" ]
                [ choice saved.name (Maybe.map .name arrangement.custom == Just saved.name) (OpenLayout saved)
                , button [ type_ "button", class "btn btn-ghost btn-xs pointer-coarse:btn-md", Html.Attributes.title "Delete", attribute "aria-label" ("Delete " ++ saved.name), onClick (DeleteLayout saved.name) ] [ text "✕" ]
                ]

        switch title isOn change =
            label [ class line ] [ input [ type_ "checkbox", class "checkbox checkbox-xs pointer-coarse:checkbox-md", checked isOn, onCheck change ] [], text title ]

        opening title action =
            button [ type_ "button", class "btn btn-sm mt-2 w-full", attribute "popovertarget" "view-menu", attribute "popovertargetaction" "hide", onClick action ] [ text title ]
    in
    div []
        [ button [ type_ "button", class "btn btn-sm", attribute "popovertarget" "view-menu", style "anchor-name" "--view-menu" ] [ text "View ▾" ]
        , div
            [ class "dropdown rounded-box bg-base-300 p-3 shadow-lg text-sm max-h-[85vh] overflow-y-auto"
            , id "view-menu"
            , attribute "popover" "auto"
            , style "position-anchor" "--view-menu"
            , attribute "role" "group"
            , attribute "aria-label" "View"
            ]
            [ switch "Toolbar" arrangement.toolbar (\shown -> Arrange { arrangement | toolbar = shown })
            , switch "Player Colors" playerColors ColorPlayers
            , fieldset [ class "mt-2" ]
                [ legend [ class "font-bold opacity-70" ] [ text "Zoom" ]
                , div [ class "grid grid-cols-3 gap-1 mt-1" ]
                    (List.map (\percent -> button [ type_ "button", class "btn btn-xs pointer-coarse:btn-md", onClick (Zoom percent) ] [ text (String.fromInt percent ++ "%") ]) zooms)
                ]
            , fieldset [ class "mt-2 max-md:hidden relative" ]
                (legend [ class "font-bold opacity-70" ] [ text "Window Layout" ]
                    :: List.map standard Layout.layouts
                    ++ List.map custom arrangement.saved
                    ++ [ button [ type_ "button", class "btn btn-sm absolute right-0 top-0", attribute "popovertarget" "view-menu", attribute "popovertargetaction" "hide", onClick SaveLayout ] [ text "Save..." ] ]
                )
            , opening "Game Parameters..." ShowParameters
            , opening "Print Map" Print
            , fieldset [ class "mt-2" ]
                (legend [ class "font-bold opacity-70" ] [ text "Dump to Text File" ] :: List.map (\kind -> opening (Dump.title kind) (DumpToFile kind)) Dump.kinds)
            , opening "Keyboard Shortcuts" ShowShortcuts
            ]
        ]


{-| Those of the original.
-}
zooms : List Int
zooms =
    [ 25, 38, 50, 75, 100, 125, 150, 200, 400 ]


line : String
line =
    "flex items-center gap-2 py-1 cursor-pointer"
