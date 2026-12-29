module Technologies exposing (Move(..), State, init, listed, move, only, view, viewTechnology)

{-| The technology browser of the original.
-}

import Dict
import Format exposing (number)
import Html exposing (Html, article, button, div, h2, h3, input, label, li, option, p, select, span, table, tbody, td, text, th, thead, tr, ul)
import Html.Attributes exposing (attribute, checked, class, classList, scope, selected, style, type_, value)
import Html.Events exposing (onCheck, onClick, onInput)
import Pane
import Picture
import Research
import Svg exposing (Svg)
import Svg.Attributes as Svg
import Turn exposing (Coverage, Technology, Turn)


{-| `category` is Nothing for all of them. `shown` is the name of a technology, Nothing for the first of those listed.
-}
type alias State =
    { category : Maybe String
    , available : Bool
    , shown : Maybe String
    }


type Move
    = Previous
    | Next


init : State
init =
    { category = Nothing, available = False, shown = Nothing }


{-| What shows this technology, whatever the player had chosen to see.
-}
only : String -> State
only name =
    { init | shown = Just name }


{-| Those that the player can go through, by category.
-}
listed : List Technology -> State -> List Technology
listed technologies { category, available } =
    technologies
        |> List.filter (\technology -> (category == Nothing || category == Just technology.category) && (not available || isAvailable technology))
        |> List.sortBy .category


isAvailable : Technology -> Bool
isAvailable technology =
    technology.research == Just 0


current : List Technology -> State -> Maybe Technology
current list { shown } =
    case List.filter (\technology -> Just technology.name == shown) list of
        found :: _ ->
            Just found

        [] ->
            List.head list


{-| After the last one comes the first one.
-}
move : Move -> List Technology -> State -> State
move direction technologies state =
    let
        list =
            case direction of
                Next ->
                    listed technologies state

                Previous ->
                    List.reverse (listed technologies state)

        after name names =
            case names of
                first :: second :: rest ->
                    if first == name then
                        Just second

                    else
                        after name (second :: rest)

                _ ->
                    List.head (List.map .name list)
    in
    case current (listed technologies state) state of
        Just technology ->
            { state | shown = after technology.name (List.map .name list) }

        Nothing ->
            state


view : (State -> msg) -> Turn -> State -> Html msg
view change turn state =
    let
        list =
            listed turn.technologies state

        shown =
            current list state

        neighbours =
            list |> List.filter (\technology -> Just technology.category == Maybe.map .category shown)
    in
    div [ class "h-full overflow-auto bg-base-100 p-4 flex flex-col gap-4" ]
        [ viewChoices change turn.technologies state
        , div [ class "flex gap-6 items-start" ]
            [ ul [ class "menu p-0 w-60 shrink-0 max-md:hidden" ] (List.map (viewName change state (Maybe.map .name shown)) neighbours)
            , case shown of
                Just technology ->
                    viewTechnology turn technology

                Nothing ->
                    p [ class "opacity-70" ] [ text "None Available" ]
            ]
        ]


viewChoices : (State -> msg) -> List Technology -> State -> Html msg
viewChoices change technologies state =
    let
        categories =
            technologies |> List.map .category |> List.sort |> unique

        choice ( key, name ) =
            option [ value key, selected (Maybe.withDefault "" state.category == key) ] [ text name ]

        choose key =
            change
                { state
                    | shown = Nothing
                    , category =
                        if key == "" then
                            Nothing

                        else
                            Just key
                }

        step direction name =
            button [ class "btn btn-sm", onClick (change (move direction technologies state)) ] [ text name ]
    in
    div [ class "flex flex-wrap gap-2 items-center" ]
        [ step Previous "<- Prev"
        , select [ class "select select-sm w-44", attribute "aria-label" "Technology category", onInput choose ]
            (List.map choice (( "", "All" ) :: List.map (\name -> ( name, name )) categories))
        , step Next "Next ->"
        , label [ class "flex gap-2 items-center" ]
            [ input [ type_ "checkbox", class "checkbox checkbox-sm", checked state.available, onCheck (\only_ -> change { state | available = only_ }) ] []
            , text "Show Only Available Technology"
            ]
        ]


{-| Of a sorted list.
-}
unique : List String -> List String
unique names =
    case names of
        first :: second :: rest ->
            if first == second then
                unique (second :: rest)

            else
                first :: unique (second :: rest)

        _ ->
            names


viewName : (State -> msg) -> State -> Maybe String -> Technology -> Html msg
viewName change state shown technology =
    li []
        [ button
            [ classList [ ( "menu-active", Just technology.name == shown ), ( "opacity-50", not (isAvailable technology) ) ]
            , attribute "aria-current"
                (if Just technology.name == shown then
                    "true"

                 else
                    "false"
                )
            , onClick (change { state | shown = Just technology.name })
            ]
            [ text technology.name ]
        ]


viewTechnology : Turn -> Technology -> Html msg
viewTechnology turn technology =
    article [ class "min-w-0 grow max-w-2xl flex flex-col gap-4" ]
        [ div [ class "flex gap-4 items-center" ]
            [ Picture.technology technology |> Maybe.map (Picture.view "size-24 shrink-0") |> Maybe.withDefault (text "")
            , div [ class "flex flex-wrap gap-x-4 gap-y-1 items-baseline" ]
                [ h2 [ class "text-xl font-bold" ] [ text technology.name ]
                , span [ class "opacity-70" ] [ text technology.category ]
                , if technology.bleedingEdge then
                    span [ class "badge badge-warning badge-sm" ] [ text "Bleeding Edge" ]

                  else
                    text ""
                ]
            ]
        , div [ class "grid gap-x-8 gap-y-4 sm:grid-cols-2" ]
            [ viewCost technology
            , viewRequired turn technology
            ]
        , if List.isEmpty technology.stats then
            text ""

          else
            div [ class "sm:max-w-80" ] [ Pane.rows (List.map (\{ name, value } -> ( name ++ ":", value )) technology.stats) ]
        , div [ class "flex flex-col gap-2" ] (List.map (\content -> p [] [ text content ]) technology.texts)
        , viewFuel technology
        , viewCoverage technology
        , unlessEmpty "text-warning" technology.warning
        , unlessEmpty
            (if technology.research == Nothing then
                "text-error"

             else
                "opacity-70"
            )
            technology.requirement
        ]


unlessEmpty : String -> String -> Html msg
unlessEmpty style content =
    if content == "" then
        text ""

    else
        p [ class style ] [ text content ]


viewCost : Technology -> Html msg
viewCost { cost, mass } =
    div []
        [ Pane.rows
            (List.concat
                [ [ ( "Ironium", number cost.minerals.ironium ++ "kT" )
                  , ( "Boranium", number cost.minerals.boranium ++ "kT" )
                  , ( "Germanium", number cost.minerals.germanium ++ "kT" )
                  , ( "Resources", number cost.resources )
                  ]
                , if mass == 0 then
                    []

                  else
                    [ ( "Mass:", number mass ++ "kT" ) ]
                ]
            )
        ]


viewRequired : Turn -> Technology -> Html msg
viewRequired turn technology =
    let
        needed { name, level } =
            Dict.get name technology.levels
                |> Maybe.map
                    (\wanted ->
                        div [ class "flex justify-between", classList [ ( "text-error", wanted > level ) ] ]
                            [ span [] [ text (Format.field name) ], span [] [ text (number wanted) ] ]
                    )
    in
    div []
        [ h3 [ class "opacity-70" ] [ text "Tech Req:" ]
        , case List.filterMap needed turn.research.fields of
            [] ->
                p [] [ text "None" ]

            list ->
                div [] list
        , p [ class "mt-2", classList [ ( "text-error", technology.research == Nothing ), ( "text-success", isAvailable technology ) ] ]
            [ text
                (case technology.research of
                    Nothing ->
                        "Unavailable"

                    Just 0 ->
                        "Available"

                    Just cost ->
                        "Cost: " ++ number cost
                )
            ]
        ]


viewFuel : Technology -> Html msg
viewFuel { fuel, safeWarp } =
    let
        most =
            fuel |> List.maximum |> Maybe.withDefault 0 |> max 100

        row warp used =
            tr [ classList [ ( "text-warning", warp > safeWarp ) ] ]
                [ th [ scope "row", class "font-normal w-0 text-right" ] [ text (String.fromInt warp) ]
                , td []
                    [ div
                        [ class "h-3 rounded-r"
                        , class
                            (if used > 100 then
                                "bg-error"

                             else
                                "bg-info"
                            )
                        , style "width" (String.fromFloat (100 * toFloat used / toFloat most) ++ "%")
                        ]
                        []
                    ]
                , td [ class "text-right w-0" ] [ text (number used ++ "%") ]
                ]
    in
    if List.isEmpty fuel then
        text ""

    else
        div []
            [ h3 [ class "opacity-70" ] [ text "Fuel Usage vs. Warp Speed" ]
            , table [ class "table table-xs" ] [ tbody [] (fuel |> List.indexedMap row |> List.drop 1) ]
            , if List.length fuel > safeWarp + 1 then
                p [ class "text-warning" ] [ text ("A ship using this engine has a 10% chance of self-destructing while traveling at warp " ++ String.fromInt (safeWarp + 1) ++ ".") ]

              else
                text ""
            ]


viewCoverage : Technology -> Html msg
viewCoverage { coverage } =
    case coverage of
        [] ->
            text ""

        first :: _ ->
            div [ class "sm:max-w-96" ]
                [ h3 [ class "opacity-70" ] [ text "Shield Coverage vs. Defense Quan" ]
                , viewCurves first
                ]


{-| The part of the bombs that 0 to 100 defenses stop, as the original draws it. The mouse shows the numbers of the nearest
points, one on each curve: the browser finds them, with a column around each quantity.
-}
viewCurves : Coverage -> Html msg
viewCurves known =
    let
        ( left, bottom ) =
            ( 36, 150 )

        x defenses =
            left + toFloat defenses * 2.7

        y share =
            bottom - share * 140

        line x1 y1 x2 y2 =
            Svg.line [ Svg.x1 (px x1), Svg.y1 (px y1), Svg.x2 (px x2), Svg.y2 (px y2), Svg.stroke "currentColor", Svg.strokeOpacity "0.5" ] []

        label anchor atX atY content =
            Svg.text_ [ Svg.x (px atX), Svg.y (px atY), Svg.textAnchor anchor, Svg.fill "currentColor", Svg.fontSize "10" ] [ Svg.text content ]

        percent value =
            [ line left (y (toFloat value / 100)) (left + 5) (y (toFloat value / 100))
            , label "end" (left - 4) (y (toFloat value / 100) + 3.5) (String.fromInt value ++ "%")
            ]

        quantity value =
            [ line (x value) bottom (x value) (bottom - 5)
            , label "middle" (x value) (bottom + 13) (String.fromInt value)
            ]

        series =
            [ { name = "Standard", color = "#7f8dff", share = stopped known.defenses known.standard }
            , { name = "Smart", color = "#f0605f", share = stopped known.defenses known.smart }
            ]

        curve { color, share } =
            Svg.polyline
                [ Svg.points (List.range 0 100 |> List.map (\defenses -> px (x defenses) ++ "," ++ px (y (share defenses))) |> String.join " ")
                , Svg.fill "none"
                , Svg.stroke color
                , Svg.strokeWidth "2"
                , Svg.strokeLinejoin "round"
                ]
                []

        swatch color atX atY =
            Svg.line [ Svg.x1 (px atX), Svg.x2 (px (atX + 12)), Svg.y1 (px (atY - 3.5)), Svg.y2 (px (atY - 3.5)), Svg.stroke color, Svg.strokeWidth "2" ] []

        legend index { name, color } =
            [ swatch color (200 + 66 * toFloat index) -2, label "start" (216 + 66 * toFloat index) -2 name ]

        dot radius defenses { color, share } =
            Svg.circle [ Svg.cx (px (x defenses)), Svg.cy (px (y (share defenses))), Svg.r radius, Svg.fill color ] []

        shown defenses { share } =
            Format.coverage (share defenses)

        -- Beside the points, on the side that has room for it
        values defenses =
            let
                boxX =
                    if defenses > 50 then
                        x defenses - 122

                    else
                        x defenses + 8

                row index one =
                    let
                        atY =
                            bottom - 25 + 13 * toFloat index
                    in
                    [ swatch one.color (boxX + 6) atY
                    , label "start" (boxX + 22) atY one.name
                    , label "end" (boxX + 108) atY (shown defenses one)
                    ]
            in
            Svg.rect [ Svg.x (px boxX), Svg.y (px (bottom - 52)), Svg.width "114", Svg.height "46", Svg.rx "3", Svg.class "fill-base-300 stroke-base-content/40" ] []
                :: label "start" (boxX + 6) (bottom - 39) ("Num " ++ String.fromInt defenses)
                :: List.concat (List.indexedMap row series)

        column defenses =
            let
                from =
                    if defenses == 10 then
                        left

                    else
                        x (defenses - 5)
            in
            Svg.g
                [ Svg.class "plot-column"
                , attribute "role" "img"
                , attribute "aria-label" (String.fromInt defenses ++ ": " ++ String.join ", " (List.map (\one -> one.name ++ " " ++ shown defenses one) series))
                ]
                [ Svg.rect
                    [ Svg.x (px from)
                    , Svg.y (px (y 1))
                    , Svg.width (px (x (defenses + 5) - from))
                    , Svg.height (px (bottom - y 1))
                    , Svg.fill "transparent"
                    , attribute "data-stays" ""
                    ]
                    []
                , Svg.g [ Svg.class "plot-values" ]
                    (line (x defenses) (y 1) (x defenses) bottom :: List.map (dot "4.5" defenses) series ++ values defenses)
                ]

        quantities =
            List.range 1 10 |> List.map ((*) 10)

        steps =
            [ 20, 40, 60, 80, 100 ]

        parts : List (Svg msg)
        parts =
            List.concat
                [ [ line left (y 1) left bottom, line left bottom (x 100) bottom, label "end" (left - 8) (bottom + 13) "Num" ]
                , label "middle" left (bottom + 13) "0" :: List.concatMap quantity steps
                , List.concatMap percent steps
                , List.concat (List.indexedMap legend series)
                , List.map curve series
                , List.concatMap (\defenses -> List.map (dot "2.5" defenses) series) quantities
                , List.map column quantities
                ]
    in
    Svg.svg [ Svg.viewBox "0 -14 324 180", Svg.class "w-full my-2", attribute "role" "group", attribute "aria-label" "Shield Coverage vs. Defense Quan" ] parts


{-| Each defense lets the same part of the bombs through: what a number of them stops tells it for any other number.
-}
stopped : Int -> Float -> Int -> Float
stopped known share defenses =
    1 - (1 - share) ^ (toFloat defenses / toFloat known)


px : Float -> String
px =
    String.fromFloat
