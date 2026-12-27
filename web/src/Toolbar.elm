module Toolbar exposing (view)

{-| Changes the settings of the map.
-}

import Format
import Html exposing (Html, button, div, label, option, select, text)
import Html.Attributes exposing (attribute, class, classList, selected, title, value)
import Html.Events exposing (onClick, onInput)
import Settings exposing (Settings, Switch(..), View(..))


{-| The keys are those of the module Keyboard. On small screens it is a single line that scrolls.
-}
view : Settings -> Html Settings
view settings =
    div
        [ class "flex items-center gap-x-4 gap-y-1 px-4 py-1 bg-base-200 *:shrink-0 max-md:overflow-x-auto md:flex-wrap"
        , attribute "role" "toolbar"
        , attribute "aria-label" "Map"
        ]
        [ div [ class "join" ]
            (List.map (viewButton settings)
                [ ( Normal, "Normal", "Who owns the planets (1)" )
                , ( Surface, "Minerals", "Minerals on the surface (2)" )
                , ( Concentration, "Concentrations", "Mineral concentrations (3)" )
                , ( Value, "Value", "What the planets are worth for your race (4)" )
                , ( Population, "Population", "How many people live on the planets (5)" )
                , ( NoPlayers, "No players", "Only the planets (6)" )
                ]
            )
        , div [ class "flex gap-1" ]
            (List.map (switchButton settings)
                [ ( Names, "Names", "Names of the planets (0)" )
                , ( Ships, "Ships", "Numbers of ships (Shift+0)" )
                , ( Routes, "Routes", "Where your fleets go (9)" )
                , ( Scanners, "Scanners", "What your scanners cover (7)" )
                , ( Minefields, "Minefields", "Minefields (8)" )
                , ( IdleOnly, "Idle only", "Hide your fleets that are going somewhere" )
                ]
            )
        , label [ class "flex items-center gap-2 text-sm" ]
            [ text "Mineral scale"
            , select
                [ class "select select-xs w-28 pointer-coarse:select-md"
                , onInput (\text -> { settings | mineralScale = String.toInt text |> Maybe.withDefault settings.mineralScale })
                ]
                (List.map (scale settings) Settings.mineralScales)
            ]
        ]


viewButton : Settings -> ( View, String, String ) -> Html Settings
viewButton settings ( wanted, name, description ) =
    pressable "join-item" name description (settings.view == wanted) { settings | view = wanted }


switchButton : Settings -> ( Switch, String, String ) -> Html Settings
switchButton settings ( switch, name, description ) =
    pressable "" name description (Settings.isOn switch settings) (Settings.flip switch settings)


pressable : String -> String -> String -> Bool -> Settings -> Html Settings
pressable classes name description pressed settings =
    button
        [ class "btn btn-xs pointer-coarse:btn-md"
        , class classes
        , classList [ ( "btn-primary", pressed ), ( "btn-secondary", not pressed ) ]
        , title description
        , attribute "aria-pressed"
            (if pressed then
                "true"

             else
                "false"
            )
        , onClick settings
        ]
        [ text name ]


scale : Settings -> Int -> Html msg
scale settings amount =
    option [ value (String.fromInt amount), selected (amount == settings.mineralScale) ] [ text (Format.number amount ++ " kT") ]
