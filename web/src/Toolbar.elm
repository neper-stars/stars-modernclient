module Toolbar exposing (Action(..), view)

{-| Changes the settings of the map, and looks for something on it.
-}

import Choice exposing (Choice)
import Format
import Html exposing (Html, button, div, input, label, li, option, select, text, ul)
import Html.Attributes exposing (attribute, checked, class, classList, id, selected, style, title, type_, value)
import Html.Events exposing (on, onClick, onInput, targetValue)
import Icon exposing (Icon)
import Json.Decode as Decode
import Settings exposing (Settings, Switch(..), View(..))
import Turn exposing (Design, Relation(..), ShipClass(..))


type Action
    = Change Settings
    | Find


{-| The keys are those of the module Keyboard. On small screens it is a single line that scrolls.
-}
view : List Design -> Settings -> Html Action
view designs settings =
    div
        [ class "flex items-center gap-x-4 gap-y-1 px-4 py-1 bg-base-200 *:shrink-0 max-md:overflow-x-auto md:flex-wrap"
        , attribute "role" "toolbar"
        , attribute "aria-label" "Toolbar"
        ]
        (List.map (Html.map Change) (viewSettings designs settings)
            ++ [ button [ class "btn btn-sm btn-secondary px-2 pointer-coarse:btn-md", title "Find Planet or Fleet", attribute "aria-label" "Find Planet or Fleet", onClick Find ] [ Icon.find ] ]
        )


viewSettings : List Design -> Settings -> List (Html Settings)
viewSettings designs settings =
    [ div [ class "join" ]
        (List.map (viewButton settings)
            [ { to = Normal, icon = Icon.normal, name = "Normal View" }
            , { to = Surface, icon = Icon.minerals, name = "Surface Mineral View" }
            , { to = Concentration, icon = Icon.concentrations, name = "Mineral Concentration View" }
            , { to = Value, icon = Icon.value, name = "Planet Value View" }
            , { to = Population, icon = Icon.population, name = "Population View" }
            , { to = NoPlayers, icon = Icon.noPlayers, name = "No Player Info View" }
            ]
        )
    , div [ class "flex gap-1" ]
        (List.map (switchButton settings)
            [ { to = Names, icon = Icon.names, name = "Planet Names Overlay" }
            , { to = Ships, icon = Icon.ships, name = "Ship Counts Overlay" }
            , { to = Routes, icon = Icon.routes, name = "Fleet Paths Overlay" }
            , { to = IdleOnly, icon = Icon.idle, name = "Idle Fleets Filter" }
            ]
        )
    , div [ class "join" ]
        (switchButton settings { to = Scanners, icon = Icon.scanners, name = "Scanner Coverage Overlay" } :: scannerPercent settings)
    , div [ class "join" ]
        (switchButton settings { to = Minefields, icon = Icon.minefields, name = "Mine Fields Overlay" } :: minefieldMenu settings)
    , div [ class "join" ]
        (switchButton settings { to = DesignFilter, icon = Icon.designs, name = "Ship Design Filter" } :: designMenu designs settings)
    , div [ class "join" ]
        (switchButton settings { to = ClassFilter, icon = Icon.classes, name = "Enemy Ship Class Filter" } :: classMenu settings)
    , label [ class "flex items-center gap-2 text-sm", title "Mineral scale" ]
        [ Icon.minerals
        , select
            [ class "select select-sm w-28 pointer-coarse:select-md"
            , attribute "aria-label" "Mineral scale"
            , onInput (\text -> { settings | mineralScale = String.toInt text |> Maybe.withDefault settings.mineralScale })
            ]
            (List.map (scale settings) Settings.mineralScales)
        ]
    ]


type alias Button a =
    { to : a, icon : Icon Settings, name : String }


viewButton : Settings -> Button View -> Html Settings
viewButton settings button =
    pressable button (settings.view == button.to) { settings | view = button.to }


switchButton : Settings -> Button Switch -> Html Settings
switchButton settings button =
    pressable button (Settings.isOn button.to settings) (Settings.flip button.to settings)


{-| As in the original, any percentage can be typed. Not a field of type number: its arrows leave no room to click,
and Enter does not confirm it in WebKit.
-}
scannerPercent : Settings -> List (Html Settings)
scannerPercent settings =
    let
        typed text =
            String.replace "%" "" text
                |> String.trim
                |> String.toInt
                |> Maybe.map (\percent -> Settings.setScannerPercent percent settings)
                -- Another record with the same values, for the field to be drawn again
                |> Maybe.withDefault { settings | scannerPercent = settings.scannerPercent }

        confirmed =
            Decode.map typed targetValue

        onEnter key =
            if key == "Enter" then
                confirmed

            else
                Decode.fail "another key"
    in
    label [ class "join-item input input-sm w-16 gap-1 px-2 pointer-coarse:input-md pointer-coarse:w-20", title "Scanner Effective %" ]
        [ input
            [ attribute "inputmode" "numeric"
            , attribute "aria-label" "Scanner Effective %"
            , value (String.fromInt settings.scannerPercent)
            , on "change" confirmed
            , on "keydown" (Decode.field "key" Decode.string |> Decode.andThen onEnter)
            ]
            []
        , text "%"
        ]
        :: menu "percent-menu"
            "Scanner Effective %"
            (List.range 1 10
                |> List.reverse
                |> List.map (\tens -> ( String.fromInt (10 * tens) ++ "%", Settings.setScannerPercent (10 * tens) settings ))
            )
            []


minefieldMenu : Settings -> List (Html Settings)
minefieldMenu settings =
    let
        choose change =
            Settings.chooseMinefields change settings
    in
    menu "minefield-menu"
        "Mine Fields Overlay"
        [ ( "All Mine Fields", choose (always Choice.all) ), ( "No Mine Fields", choose (always Choice.none) ) ]
        (List.map
            (\( relation, name ) -> ( name, settings.minefields && Choice.has relation settings.minefieldsOf, choose (Choice.flip relation) ))
            [ ( Self, "Mine Fields of Yours" ), ( Friend, "Mine Fields of Friends" ), ( Neutral, "Mine Fields of Neutrals" ), ( Enemy, "Mine Fields of Enemies" ) ]
        )


designMenu : List Design -> Settings -> List (Html Settings)
designMenu designs settings =
    let
        choose change =
            Settings.chooseDesigns (List.map .id designs) change settings
    in
    menu "design-menu"
        "Design Filter Menu"
        (shortcuts choose)
        (List.map (\design -> ( design.name, Choice.has design.id settings.designs, choose (Choice.flip design.id) )) designs)


classMenu : Settings -> List (Html Settings)
classMenu settings =
    let
        classes =
            [ ( Colony, "Colony" )
            , ( Freighter, "Freighter" )
            , ( Scout, "Scout" )
            , ( Warship, "Warship" )
            , ( Utility, "Utility" )
            , ( Bomber, "Bomber" )
            , ( Miner, "Miner" )
            , ( FuelTransport, "Fuel Transport" )
            ]

        choose change =
            Settings.chooseClasses (List.map Tuple.first classes) change settings
    in
    menu "class-menu"
        "Enemy Class Filter Menu"
        (shortcuts choose)
        (List.map (\( shipClass, name ) -> ( name, Choice.has shipClass settings.classes, choose (Choice.flip shipClass) )) classes)


shortcuts : ((Choice a -> Choice a) -> Settings) -> List ( String, Settings )
shortcuts choose =
    [ ( "All Designs", choose (always Choice.all) ), ( "Invert Filter", choose Choice.invert ), ( "No Designs", choose (always Choice.none) ) ]


{-| A button and what it opens. The browser opens and closes it, above everything: on small screens the toolbar
scrolls, and would cut it.
-}
menu : String -> String -> List ( String, Settings ) -> List ( String, Bool, Settings ) -> List (Html Settings)
menu name description actions items =
    [ button
        [ class "join-item btn btn-sm btn-secondary px-1 pointer-coarse:btn-md"
        , attribute "popovertarget" name
        , style "anchor-name" ("--" ++ name)
        , title description
        , attribute "aria-label" description
        ]
        [ text "▾" ]
    , div
        [ class "dropdown rounded-box bg-base-300 p-3 shadow-lg"
        , id name
        , attribute "popover" "auto"
        , style "position-anchor" ("--" ++ name)
        , attribute "role" "group"
        , attribute "aria-label" description
        ]
        [ div [ class "flex flex-wrap gap-1 max-w-60" ]
            (List.map (\( action, settings ) -> button [ class "btn btn-xs pointer-coarse:btn-md", onClick settings ] [ text action ]) actions)
        , ul [ class "mt-2 empty:hidden" ]
            (List.map
                (\( item, chosen, settings ) ->
                    li []
                        [ label [ class "flex items-center gap-2 py-1 text-sm cursor-pointer" ]
                            [ input [ type_ "checkbox", class "checkbox checkbox-xs pointer-coarse:checkbox-md", checked chosen, on "change" (Decode.succeed settings) ] []
                            , text item
                            ]
                        ]
                )
                items
            )
        ]
    ]


pressable : Button a -> Bool -> Settings -> Html Settings
pressable { icon, name } pressed settings =
    button
        [ class "join-item btn btn-sm px-2 pointer-coarse:btn-md"
        , classList [ ( "btn-primary", pressed ), ( "btn-secondary", not pressed ) ]
        , title name
        , attribute "aria-label" name
        , attribute "aria-pressed"
            (if pressed then
                "true"

             else
                "false"
            )
        , onClick settings
        ]
        [ icon ]


scale : Settings -> Int -> Html msg
scale settings amount =
    option [ value (String.fromInt amount), selected (amount == settings.mineralScale) ] [ text (Format.number amount ++ " kT") ]
