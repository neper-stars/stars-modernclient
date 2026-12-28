module ViewMenu exposing (Action(..), view)

{-| The menu View of the original: what is on the screen, and the parameters of the game.
-}

import Dump
import Html exposing (Html, button, div, fieldset, input, label, legend, text)
import Html.Attributes exposing (attribute, checked, class, id, name, style, type_)
import Html.Events exposing (on, onCheck, onClick)
import Json.Decode as Decode
import Layout exposing (Layout)


type Action
    = Arrange Layout.Arrangement
    | ColorPlayers Bool
    | Find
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
        choice ( one, title ) =
            label [ class line ]
                [ input [ type_ "radio", name "layout", class "radio radio-xs pointer-coarse:radio-md", checked (one == layout), on "change" (Decode.succeed (Arrange (Layout.choose one arrangement))) ] []
                , text title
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
            , fieldset [ class "mt-2 max-md:hidden" ]
                (legend [ class "font-bold opacity-70" ] [ text "Window Layout" ] :: List.map choice Layout.layouts)
            , opening "Find..." Find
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
