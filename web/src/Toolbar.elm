module Toolbar exposing (view)

{-| Changes the settings of the map.
-}

import Choice exposing (Choice)
import Format
import Html exposing (Html, button, div, input, label, li, option, select, text, ul)
import Html.Attributes exposing (attribute, checked, class, classList, id, selected, style, title, type_, value)
import Html.Events exposing (on, onClick, onInput, targetValue)
import Json.Decode as Decode
import Settings exposing (Settings, Switch(..), View(..))
import Turn exposing (Design, Relation(..), ShipClass(..))


{-| The keys are those of the module Keyboard. On small screens it is a single line that scrolls.
-}
view : List Design -> Settings -> Html Settings
view designs settings =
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
                , ( IdleOnly, "Idle only", "Your fleets without orders, and those of others that move" )
                ]
            )
        , div [ class "join" ]
            (switchButton settings ( Scanners, "Scanners", "What your scanners cover (7)" ) :: scannerPercent settings)
        , div [ class "join" ]
            (switchButton settings ( Minefields, "Minefields", "Minefields (8)" ) :: minefieldMenu settings)
        , div [ class "join" ]
            (switchButton settings ( DesignFilter, "My ships", "Only your ships of the chosen designs" ) :: designMenu designs settings)
        , div [ class "join" ]
            (switchButton settings ( ClassFilter, "Other ships", "Only the ships of others of the chosen classes" ) :: classMenu settings)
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
    pressable "join-item" name description (Settings.isOn switch settings) (Settings.flip switch settings)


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
    label [ class "join-item input input-xs w-14 gap-1 px-2 pointer-coarse:input-md pointer-coarse:w-20", title "Percentage of the scanner ranges to show" ]
        [ input
            [ attribute "inputmode" "numeric"
            , attribute "aria-label" "Scanner percentage"
            , value (String.fromInt settings.scannerPercent)
            , on "change" confirmed
            , on "keydown" (Decode.field "key" Decode.string |> Decode.andThen onEnter)
            ]
            []
        , text "%"
        ]
        :: menu "percent-menu"
            "Choose the scanner percentage"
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
        "Choose the minefields"
        [ ( "All", choose (always Choice.all) ), ( "None", choose (always Choice.none) ) ]
        (List.map
            (\( relation, name ) -> ( name, settings.minefields && Choice.has relation settings.minefieldsOf, choose (Choice.flip relation) ))
            [ ( Self, "Yours" ), ( Friend, "Of friends" ), ( Neutral, "Of neutrals" ), ( Enemy, "Of enemies" ) ]
        )


designMenu : List Design -> Settings -> List (Html Settings)
designMenu designs settings =
    let
        choose change =
            Settings.chooseDesigns (List.map .id designs) change settings
    in
    menu "design-menu"
        "Choose your designs"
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
        "Choose the classes of ships"
        (shortcuts choose)
        (List.map (\( shipClass, name ) -> ( name, Choice.has shipClass settings.classes, choose (Choice.flip shipClass) )) classes)


shortcuts : ((Choice a -> Choice a) -> Settings) -> List ( String, Settings )
shortcuts choose =
    [ ( "All", choose (always Choice.all) ), ( "Invert", choose Choice.invert ), ( "None", choose (always Choice.none) ) ]


{-| A button and what it opens. The browser opens and closes it, above everything: on small screens the toolbar
scrolls, and would cut it.
-}
menu : String -> String -> List ( String, Settings ) -> List ( String, Bool, Settings ) -> List (Html Settings)
menu name description actions items =
    [ button
        [ class "join-item btn btn-xs btn-secondary px-1 pointer-coarse:btn-md"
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
