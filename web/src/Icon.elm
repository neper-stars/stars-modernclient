module Icon exposing (Icon, classes, compass, compassPath, concentrations, designs, find, idle, minefields, minerals, names, noPlayers, normal, population, routes, scanners, ships, starbase, value)

{-| Small drawings of what the map shows, in its colors. Two of them come from game-icons.net, see THIRD\_PARTY.md.
-}

import Html exposing (Html)
import Html.Attributes
import Svg exposing (Svg, circle, g, path, polygon, polyline, rect, svg, text, text_)
import Svg.Attributes exposing (class, cx, cy, d, fill, fontSize, fontWeight, height, points, r, stroke, strokeLinecap, strokeLinejoin, strokeWidth, transform, viewBox, width, x, y)


type alias Icon msg =
    Html msg


{-| Hidden from screen readers: the buttons have names.
-}
icon : String -> List (Svg msg) -> Icon msg
icon size =
    svg [ viewBox ("0 0 " ++ size ++ " " ++ size), class "size-4 shrink-0 pointer-coarse:size-6", Html.Attributes.attribute "aria-hidden" "true" ]


disc : String -> Float -> Float -> Float -> Svg msg
disc color radius left top =
    circle [ cx (String.fromFloat left), cy (String.fromFloat top), r (String.fromFloat radius), fill color ] []


{-| A fleet, as on the map.
-}
ship : String -> Float -> Float -> Float -> Svg msg
ship color size left top =
    polygon
        [ points "0,-1 0.8,1 -0.8,1"
        , fill color
        , transform ("translate(" ++ String.fromFloat left ++ " " ++ String.fromFloat top ++ ") scale(" ++ String.fromFloat size ++ ")")
        ]
        []


green : String
green =
    "#00e600"


yellow : String
yellow =
    "#ffff00"


red : String
red =
    "#ff5c5c"


blue : String
blue =
    "#a5b4ff"


white : String
white =
    "currentColor"


normal : Icon msg
normal =
    icon "24" [ disc green 7 10 14, rect [ x "16", y "2", width "6", height "6", fill yellow ] [] ]


{-| The tool that draws circles: its needle at the left, its pencil at the right.
-}
compass : Icon msg
compass =
    icon "24" [ path [ d compassPath, fill "none", stroke white, strokeWidth "2", strokeLinecap "round", strokeLinejoin "round" ] [] ]


{-| In a square of 24: the needle ends at (5, 22), the pencil at (19, 22).
-}
compassPath : String
compassPath =
    "M12 1v2M12 3a2 2 0 1 0 0 4a2 2 0 1 0 0-4M11 7L5 22M13 7L19 22M8 15q4 3 8 0"


{-| The magnifying glass of the original.
-}
find : Icon msg
find =
    icon "24"
        [ circle [ cx "9.5", cy "9.5", r "6.5", fill "none", stroke white, strokeWidth "2.5" ] []
        , path [ d "M14.5 14.5 L21.5 21.5", fill "none", stroke white, strokeWidth "4", strokeLinecap "round" ] []
        ]


axes : Svg msg
axes =
    path [ d "M2 2v20h20", fill "none", stroke white, strokeWidth "2" ] []


minerals : Icon msg
minerals =
    let
        bar color left top =
            rect [ x left, y (String.fromInt top), width "4", height (String.fromInt (20 - top)), fill color ] []
    in
    icon "24" [ axes, bar "#6c8cff" "5" 5, bar green "11" 12, bar yellow "17" 8 ]


{-| The marks of the bars in the summary of a planet.
-}
concentrations : Icon msg
concentrations =
    let
        row color left top =
            g []
                [ path [ d ("M2 " ++ String.fromInt top ++ "h20"), stroke color, strokeWidth "2" ] []
                , polygon [ points "0,-3.5 3.5,0 0,3.5 -3.5,0", fill white, transform ("translate(" ++ left ++ " " ++ String.fromInt top ++ ")") ] []
                ]
    in
    icon "24" [ row "#6c8cff" "17" 4, row green "7" 12, row yellow "12" 20 ]


value : Icon msg
value =
    icon "24"
        [ circle [ cx "6.5", cy "7", r "3.5", fill "none", stroke white, strokeWidth "2.5" ] []
        , circle [ cx "17.5", cy "17", r "3.5", fill "none", stroke white, strokeWidth "2.5" ] []
        , path [ d "M19 3L5 21", stroke white, strokeWidth "2.5", strokeLinecap "round" ] []
        ]


{-| "Team upgrade" by Delapouite, from game-icons.net.
-}
population : Icon msg
population =
    icon "512" [ path [ fill white, d "M96.37 32l-48 64h32v64h32.03V96h32L96.37 32zm160.03 0l-48 64h32v64h32V96h32l-48-64zm160 0l-48 64h32v64h32V96h32l-48-64zM96.37 192c-17.2 0-32.5 18.4-32.5 42.5 0 12.4 4.1 23.4 10.3 31l6.2 7.8-9.9 1.5c-9.4 1.5-15.8 6-21.1 13.1-5.3 7.1-9.2 16.9-11.6 28.4-4.7 20.9-4.8 46.6-4.8 69h25.9l6.3 98h59.73l7.2-98h27.3c-.1-22.1-1.2-47.5-6.3-68.3-2.8-11.3-6.7-21.2-12-28.4-5.1-7.1-11.4-11.6-19.9-13.2l-9.7-1.8 6.4-7.5c6.4-7.8 10.8-18.9 10.8-31.6 0-22.7-13.7-40.4-29.13-42.5h-3.2zm160.03 0c-17.2 0-32.5 18.4-32.5 42.5 0 12.4 4.1 23.4 10.3 31l6.2 7.8-9.9 1.5c-9.4 1.5-15.8 6-21.1 13.1-5.3 7.1-9.2 16.9-11.6 28.4-4.7 20.9-4.8 46.6-4.8 69h25.9l6.3 98h59.7l7.2-98h27.3c-.1-22.1-1.2-47.5-6.3-68.3-2.8-11.3-6.7-21.2-12-28.4-5.1-7.1-11.4-11.6-19.9-13.2l-9.7-1.8 6.4-7.5c6.4-7.8 10.8-18.9 10.8-31.6 0-22.7-13.7-40.4-29.1-42.5h-3.2zm160 0c-17.1 0-32.4 18.4-32.4 42.5 0 12.4 4.1 23.4 10.3 31l6.2 7.8-9.9 1.5c-9.4 1.5-15.9 6-21.2 13.1-5.3 7.1-9.2 16.9-11.6 28.4-4.7 20.9-4.8 46.6-4.8 69h25.9l6.4 98h59.6l7.3-98h27.2c-.1-22.1-1.2-47.5-6.2-68.3-2.8-11.3-6.8-21.2-12.1-28.4-5.1-7.1-11.4-11.6-19.8-13.2l-9.7-1.8 6.3-7.5c6.4-7.8 10.8-18.9 10.8-31.6 0-22.7-13.7-40.4-29.1-42.5h-3.2z" ] [] ]


noPlayers : Icon msg
noPlayers =
    icon "24" [ disc white 3 6 6, disc white 2 17 5, disc white 2 11 13, disc white 3 18 18, disc white 2 5 19 ]


names : Icon msg
names =
    icon "24"
        [ disc green 3.5 12 5
        , text_ [ x "0", y "22", fontSize "13", fontWeight "bold", fill white ] [ text "Abc" ]
        ]


ships : Icon msg
ships =
    icon "24"
        [ ship blue 7 7 15
        , text_ [ x "12", y "12", fontSize "14", fontWeight "bold", fill white ] [ text "3" ]
        ]


routes : Icon msg
routes =
    icon "24"
        [ polyline [ points "5,18 13,6 21,14", fill "none", stroke blue, strokeWidth "2", strokeLinejoin "round" ] []
        , ship white 5 5 18
        , disc green 2.5 13 6
        , disc green 2.5 21 14
        ]


idle : Icon msg
idle =
    icon "24"
        [ ship blue 7 7 16
        , path [ d "M12 11h5l-5 6h5M17 2h5l-5 6h5", fill "none", stroke white, strokeWidth "2", strokeLinejoin "round" ] []
        ]


{-| "Radar dish" by Lorc, from game-icons.net.
-}
scanners : Icon msg
scanners =
    icon "512" [ path [ fill white, d "M227.47 31.47c-67.048 70.547-83.972 178.936-32.907 267.467 51.07 88.544 153.333 128.083 247.906 105.22l-215-372.688zm232.81 82.155c-5.05.133-10.127 1.48-14.81 4.188-11.303 6.53-17.02 19.035-15.44 31.218l-96.31 29.25 34.842 60.345L442 169.812c9.755 7.504 23.456 8.826 34.78 2.282 14.992-8.663 20.117-27.822 11.47-42.813-5.945-10.305-16.856-15.948-27.97-15.655zm-311.874 107.5l-26.656 4.688 10.688 60.53-42.063 39.376 18.688 32.124 58.656-17.813 3.155 4.158L53.53 493.094h78.345l85.344-21.53 52.686 21.53h50.563l-7.064-45.78.813-.22-.97-.625-4.75-30.72c-6.82-2.366-13.532-5.066-20.125-8.03l3.844 24.967-51-33.437 18.75-6.594c-6.528-4.05-12.883-8.437-19.033-13.125l-19.375 6.814-39.625-26 5.813-7.375 15.156-9.658c-9.043-10.742-17.264-22.432-24.53-35.03-16-27.74-25.828-57.3-29.97-87.157zm21.906 153.97l29.094 19.06-61.062 21.5 31.97-40.56zm48.72 31.967l49.343 32.344-49.78 12.563-58.845-24.033 59.28-20.875zm-94.813 26.532l5.718 2.312 58.125 23.75L82.75 486.22l41.47-52.626zm170.968 18.312l5.187 33.438-52.625-21.47 45.813-11.562 1.625-.406z" ] [] ]


minefields : Icon msg
minefields =
    icon "24"
        [ path [ d "M12 2v20M2 12h20M5 5l14 14M19 5L5 19", stroke white, strokeWidth "2", strokeLinecap "round" ] []
        , disc "#c9b458" 6.5 12 12
        , disc "#5d5330" 2 12 12
        ]


designs : Icon msg
designs =
    filtered blue


classes : Icon msg
classes =
    filtered red


{-| Ships and a funnel.
-}
filtered : String -> Icon msg
filtered color =
    icon "24"
        [ ship color 5 6 7
        , ship color 5 6 18
        , path [ d "M11 5h12l-4.5 6v8l-3-2v-6z", fill white ] []
        ]


{-| Beside the name of a planet, in the yellow of the map.
-}
starbase : Icon msg
starbase =
    icon "24" [ rect [ x "2", y "10", width "20", height "4", fill yellow ] [], rect [ x "8", y "3", width "8", height "18", fill yellow ] [] ]
