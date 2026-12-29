module Shortcuts exposing (view)

{-| The keys that Keyboard.elm knows. The text is ours: the help of the original is not ours to publish.
-}

import Dialog
import Html exposing (Html, button, dd, div, dl, dt, kbd, text)
import Html.Attributes exposing (class, type_)
import Html.Events exposing (onClick)


{-| `generates` tells whether the player has the years generated.
-}
view : { close : msg, generates : Bool } -> Html msg
view { close, generates } =
    let
        line ( keys, what ) =
            [ dt [ class "flex flex-wrap gap-1 content-start" ] (List.map (\key -> kbd [ class "kbd kbd-sm" ] [ text key ]) keys), dd [] [ text what ] ]
    in
    Dialog.view { title = "Keyboard Shortcuts", cancel = close }
        [ dl [ class "grid grid-cols-[minmax(4rem,9rem)_minmax(0,1fr)] gap-x-4 gap-y-1.5 text-sm" ] (shortcuts |> List.filter (\( keys, _ ) -> generates || keys /= [ "F9" ]) |> List.concatMap line)
        , div [ class "flex justify-end" ] [ button [ type_ "button", class "btn btn-sm", onClick close ] [ text "Close" ] ]
        ]


shortcuts : List ( List String, String )
shortcuts =
    [ ( [ "F1" ], "This list" )
    , ( [ "F2" ], "Technology Browser" )
    , ( [ "F3" ], "The next report: planets, fleets, others' fleets, battles, then the map again" )
    , ( [ "F4" ], "Ship Design" )
    , ( [ "F5" ], "Research" )
    , ( [ "F6" ], "Battle Plans" )
    , ( [ "F7" ], "Player Relations" )
    , ( [ "F8" ], "Race" )
    , ( [ "F9" ], "Generate" )
    , ( [ "F10" ], "Score" )
    , ( [ "Esc" ], "Close the page or the dialog, put the compass away" )
    , ( [ "Ctrl F" ], "Find a planet or a fleet" )
    , ( [ "1", "2", "3" ], "Views of the map: normal, surface minerals, mineral concentrations" )
    , ( [ "4", "5", "6" ], "Views of the map: planet values, population, no player info" )
    , ( [ "7", "8", "9" ], "Show or hide the scanners, the mine fields, the fleet paths" )
    , ( [ "0", "Shift 0" ], "Show or hide the planet names, the ship counts" )
    , ( [ "+", "-" ], "Zoom in, zoom out" )
    , ( [ "Shift ←", "↑", "→", "↓" ], "Move the map" )
    , ( [ "v" ], "Show on the map what the command pane has" )
    , ( [ "f" ], "Your first planet, then your first fleet" )
    , ( [ "p", "n" ], "Previous, next planet or fleet of yours" )
    , ( [ "P", "N" ], "Previous, next planet of yours with a starbase" )
    , ( [ "[", "]" ], "Previous, next fleet of the other players" )
    , ( [ "↑", "↓" ], "Previous, next message" )
    , ( [ "Home", "End" ], "First, last message" )
    , ( [ "Enter" ], "Go to what the message is about" )
    , ( [ "q" ], "Production of the planet" )
    , ( [ "Shift", "Ctrl" ], "With a click that adds, removes or moves one thing: 10, 100, and more with both" )
    , ( [ "r" ], "Rename the fleet" )
    , ( [ ",", "." ], "Warp speed of the fleet to the waypoint: one less, one more" )
    , ( [ "Delete", "Backspace" ], "Delete the selected waypoint, or the selected circle" )
    ]
