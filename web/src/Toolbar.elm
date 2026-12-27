module Toolbar exposing (view)

{-| Changes the settings of the map.
-}

import Format
import Html exposing (Html, button, div, label, option, select, text)
import Html.Attributes exposing (attribute, class, classList, selected, title, value)
import Html.Events exposing (onClick, onInput)
import Settings exposing (Settings, View(..))


view : Settings -> Html Settings
view settings =
    div [ class "flex flex-wrap items-center gap-x-4 gap-y-1 px-4 py-1 bg-base-200", attribute "role" "toolbar", attribute "aria-label" "Map" ]
        [ div [ class "join" ]
            (List.map (viewButton settings)
                [ ( Normal, "Normal", "Who owns the planets" )
                , ( Surface, "Minerals", "Minerals on the surface" )
                , ( Concentration, "Concentrations", "Mineral concentrations" )
                , ( Value, "Value", "What the planets are worth for your race" )
                , ( Population, "Population", "How many people live on the planets" )
                ]
            )
        , div [ class "flex flex-wrap gap-1" ]
            [ toggle "Names" "Names of the planets" settings.names { settings | names = not settings.names }
            , toggle "Ships" "Numbers of ships" settings.ships { settings | ships = not settings.ships }
            , toggle "Routes" "Where your fleets go" settings.routes { settings | routes = not settings.routes }
            , toggle "Scanners" "What your scanners cover" settings.scanners { settings | scanners = not settings.scanners }
            , toggle "Minefields" "Minefields" settings.minefields { settings | minefields = not settings.minefields }
            , toggle "Idle only" "Hide your fleets that are going somewhere" settings.idleOnly { settings | idleOnly = not settings.idleOnly }
            ]
        , label [ class "flex items-center gap-2 text-sm" ]
            [ text "Mineral scale"
            , select
                [ class "select select-xs w-28"
                , onInput (\text -> { settings | mineralScale = String.toInt text |> Maybe.withDefault settings.mineralScale })
                ]
                (List.map (scale settings) Settings.mineralScales)
            ]
        ]


viewButton : Settings -> ( View, String, String ) -> Html Settings
viewButton settings ( wanted, name, description ) =
    pressable "join-item" name description (settings.view == wanted) { settings | view = wanted }


toggle : String -> String -> Bool -> Settings -> Html Settings
toggle =
    pressable ""


pressable : String -> String -> String -> Bool -> Settings -> Html Settings
pressable classes name description pressed settings =
    button
        [ class "btn btn-xs"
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
