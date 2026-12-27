module Scores exposing (Move(..), Page(..), State, conditionText, init, scale, view, years)

{-| The score dialog of the original: the scores of this year, the victory conditions, and the scores of all the years.
-}

import Format exposing (number)
import Html exposing (Html, button, div, h2, label, option, p, select, span, table, tbody, td, text, th, thead, tr)
import Html.Attributes exposing (attribute, class, classList, scope, selected, style, tabindex, value)
import Html.Events exposing (on, onBlur, onClick, onInput, preventDefaultOn)
import Json.Decode as Decode
import Svg exposing (Svg, polyline, svg)
import Svg.Attributes
import Turn exposing (Condition, ConditionKind(..), Player, Relation(..), Score, Turn)


{-| `measure` is the name of what the timeline shows, and `pointed` the year that the player points at.
-}
type alias State =
    { page : Page
    , measure : String
    , pointed : Maybe Int
    }


type Page
    = PlayerScores
    | VictoryConditions
    | ProgressTimeline


init : State
init =
    { page = PlayerScores, measure = "Planets", pointed = Nothing }


type alias Measure =
    { name : String
    , get : Score -> Int
    }


{-| Those of the timeline too.
-}
measures : List Measure
measures =
    [ Measure "Planets" .planets
    , Measure "Starbases" .starbases
    , Measure "Unarmed Ships" .unarmedShips
    , Measure "Escort Ships" .escortShips
    , Measure "Capital Ships" .capitalShips
    , Measure "Tech Levels" .techLevels
    , Measure "Resources" .resources
    , Measure "Score" .score
    ]


view : (State -> msg) -> Turn -> State -> Html msg
view change turn state =
    div [ class "h-full overflow-auto bg-base-100 p-4 flex flex-col gap-4" ]
        [ div [ class "join" ]
            [ tab change state PlayerScores "Player Scores"
            , tab change state VictoryConditions "Victory Conditions"
            , tab change state ProgressTimeline "Progress Timeline"
            ]
        , case state.page of
            PlayerScores ->
                viewScores turn

            VictoryConditions ->
                viewVictory turn

            ProgressTimeline ->
                viewTimeline change turn state
        ]


tab : (State -> msg) -> State -> Page -> String -> Html msg
tab change state page name =
    button
        [ class "join-item btn btn-sm"
        , classList [ ( "btn-primary", state.page == page ) ]
        , attribute "aria-pressed"
            (if state.page == page then
                "true"

             else
                "false"
            )
        , onClick (change { state | page = page, pointed = Nothing })
        ]
        [ text name ]


thisYear : Turn -> Player -> Maybe Score
thisYear turn player =
    turn.scores |> List.filter (\score -> score.player == player.id && score.year == turn.year) |> List.head


playerHeadings : Turn -> List (Html msg)
playerHeadings turn =
    List.map
        (\player ->
            th
                [ scope "col"
                , class "text-right"
                , classList
                    [ ( "opacity-50", player.dead )
                    , ( "text-accent", thisYear turn player |> Maybe.map .winner |> Maybe.withDefault False )
                    ]
                ]
                [ text player.name ]
        )
        turn.players


viewScores : Turn -> Html msg
viewScores turn =
    let
        known player =
            if player.dead then
                Nothing

            else
                thisYear turn player

        row name get isBest =
            tr []
                (th [ scope "row", class "font-normal opacity-70" ] [ text name ]
                    :: List.map
                        (\player ->
                            case known player |> Maybe.andThen get of
                                Just amount ->
                                    td [ class "text-right", classList [ ( "text-accent", isBest amount ) ] ] [ text (number amount) ]

                                Nothing ->
                                    td [] []
                        )
                        turn.players
                )

        best get =
            turn.players |> List.filterMap (thisYear turn) |> List.map get |> List.maximum |> Maybe.withDefault 0
    in
    div [ class "overflow-x-auto shrink-0" ]
        [ table [ class "table table-sm w-auto whitespace-nowrap" ]
            [ thead [] [ tr [] (td [] [] :: playerHeadings turn) ]
            , tbody []
                (List.map (\{ name, get } -> row name (get >> Just) ((==) (best get))) measures
                    ++ [ row "Rank" .rank ((==) 1) ]
                )
            ]
        ]


viewVictory : Turn -> Html msg
viewVictory turn =
    let
        met condition player =
            thisYear turn player |> Maybe.map (\score -> List.member condition.kind score.met) |> Maybe.withDefault False

        mark condition player =
            if met condition player then
                td
                    [ class "text-right"
                    , classList [ ( "opacity-50", player.dead || not condition.chosen ), ( "text-accent", thisYear turn player |> Maybe.map .winner |> Maybe.withDefault False ) ]
                    ]
                    [ text "✓" ]

            else
                td [] []
    in
    div [ class "flex flex-col gap-2 shrink-0" ]
        [ div [ class "overflow-x-auto" ]
            [ table [ class "table table-sm w-auto" ]
                [ thead [] [ tr [] (td [] [] :: playerHeadings turn) ]
                , tbody []
                    (List.map
                        (\condition ->
                            tr []
                                (th [ scope "row", class "font-normal", classList [ ( "opacity-50", not condition.chosen ) ] ] [ text (conditionText condition) ]
                                    :: List.map (mark condition) turn.players
                                )
                        )
                        turn.victory.conditions
                    )
                ]
            ]
        , p [] [ text ("Winner must meet " ++ String.fromInt turn.victory.needed ++ " of the above selected criteria.") ]
        , p [] [ text ("At least " ++ String.fromInt turn.victory.years ++ " years must pass before a winner is declared.") ]
        ]


conditionText : Condition -> String
conditionText condition =
    let
        amount =
            String.fromInt condition.value
    in
    case condition.kind of
        OwnPlanets ->
            "Owns " ++ amount ++ " planets."

        AttainTech ->
            "Attains Tech " ++ amount ++ " in " ++ String.fromInt condition.fields ++ " fields."

        ExceedScore ->
            "Exceeds a score of " ++ amount ++ "."

        ExceedSecond ->
            "Exceeds second place score by " ++ amount ++ "%."

        HaveProduction ->
            "Has a production capacity of " ++ amount ++ " thousand."

        OwnCapitalShips ->
            "Owns " ++ amount ++ " capital ships."

        HighestScore ->
            "Has the highest score after " ++ amount ++ " years."



-- TIMELINE


{-| The first and the last years of the timeline, and the years between two labels, as in the original: it shows a
century.
-}
years : Int -> { first : Int, span : Int, step : Int }
years year =
    let
        age =
            year - 2400

        fives =
            max 5 ((age + 4) // 5 * 5)
    in
    { first = 2400 + max 0 (age - 100)
    , span =
        if fives > 100 then
            100

        else if fives > 50 then
            (fives + 5) // 10 * 10

        else
            fives
    , step =
        if fives > 50 then
            10

        else
            5
    }


{-| The largest value of the chart, and how far its lines are, as in the original.
-}
scale : List Int -> { most : Int, step : Int }
scale amounts =
    let
        most =
            max 5 (Maybe.withDefault 0 (List.maximum amounts))
    in
    { most = most
    , step =
        [ ( 12, 1 ), ( 25, 2 ), ( 60, 5 ), ( 120, 10 ), ( 300, 25 ), ( 600, 50 ), ( 1200, 100 ), ( 6000, 500 ), ( 12000, 1000 ) ]
            |> List.filter (\( limit, _ ) -> most <= limit)
            |> List.head
            |> Maybe.map Tuple.second
            |> Maybe.withDefault (most // 12 // 500 * 500)
    }


type alias Series =
    { player : Player
    , color : String
    , dashed : Bool
    , points : List ( Int, Int )
    }


{-| Colors that people who do not see all of them can tell apart, in this order on this background. Past them, the lines
are dashed.
-}
colors : List String
colors =
    [ "#338ced", "#e76624", "#00a888", "#d28e05", "#e24d8b", "#0aac23", "#9887ef", "#eb6263" ]


{-| The player is white, as in the original. The others keep their color whatever the timeline shows.
-}
seriesOf : Turn -> Measure -> List Series
seriesOf turn measure =
    let
        ( own, others ) =
            List.partition (\player -> player.id == turn.player) turn.players

        series player ( color, dashed ) =
            { player = player
            , color = color
            , dashed = dashed
            , points = turn.scores |> List.filter (\score -> score.player == player.id) |> List.map (\score -> ( score.year, measure.get score ))
            }

        styles =
            List.map (\color -> ( color, False )) colors ++ List.map (\color -> ( color, True )) colors
    in
    List.map (\player -> series player ( "#ffffff", False )) own
        ++ List.map2 series others styles
        |> List.filter (\{ points } -> points /= [])


viewTimeline : (State -> msg) -> Turn -> State -> Html msg
viewTimeline change turn state =
    let
        measure =
            measures |> List.filter (\{ name } -> name == state.measure) |> List.head |> Maybe.withDefault (Measure "Planets" .planets)

        list =
            seriesOf turn measure
    in
    div [ class "flex flex-col gap-3 max-w-5xl shrink-0" ]
        [ label [ class "flex items-center gap-2" ]
            [ h2 [ class "font-bold" ] [ text "History of" ]
            , select [ class "select select-sm w-auto", onInput (\name -> change { state | measure = name }) ]
                (List.map (\{ name } -> option [ value name, selected (name == measure.name) ] [ text name ]) measures)
            ]
        , div [ class "flex flex-wrap gap-x-4" ] (List.map (\series -> span [ class "flex items-center gap-2" ] [ key series, text series.player.name ]) list)
        , chart change turn state list
        , timelineTable list
        ]


key : Series -> Html msg
key series =
    svg [ Svg.Attributes.class "w-5 h-2 shrink-0", Svg.Attributes.viewBox "0 0 20 8", attribute "aria-hidden" "true" ]
        [ line series "0,4 20,4" ]


line : Series -> String -> Svg msg
line { color, dashed } points =
    polyline
        [ Svg.Attributes.points points
        , Svg.Attributes.fill "none"
        , Svg.Attributes.stroke color
        , Svg.Attributes.strokeWidth "2"
        , Svg.Attributes.strokeLinecap "round"
        , Svg.Attributes.strokeLinejoin "round"
        , Svg.Attributes.strokeDasharray
            (if dashed then
                "2 5"

             else
                "none"
            )
        , attribute "vector-effect" "non-scaling-stroke"
        ]
        []


chart : (State -> msg) -> Turn -> State -> List Series -> Html msg
chart change turn state list =
    let
        { first, span, step } =
            years turn.year

        vertical =
            scale (List.concatMap (.points >> List.map Tuple.second) list)

        left year =
            100 * toFloat (year - first) / toFloat span

        top amount =
            100 - 100 * toFloat amount / toFloat vertical.most

        percent amount =
            String.fromFloat amount ++ "%"

        shown =
            List.map (\series -> { series | points = List.filter (\( year, _ ) -> year >= first) series.points }) list

        path points =
            case points of
                [ ( year, amount ) ] ->
                    -- A round end makes it a dot
                    path [ ( year, amount ), ( year, amount ) ]

                _ ->
                    points |> List.map (\( year, amount ) -> String.fromFloat (left year) ++ "," ++ String.fromFloat (top amount)) |> String.join " "

        yearLabels =
            List.range 0 (span // step) |> List.map (\index -> first + index * step)

        amountLabels =
            List.range 1 ((vertical.most - 1) // vertical.step) |> List.map ((*) vertical.step)

        pointed =
            state.pointed |> Maybe.map (clamp first turn.year)

        point year =
            change { state | pointed = Just (clamp first turn.year year) }
    in
    div [ class "pl-14 pr-6 pt-2 pb-7" ]
        [ div
            [ class "relative h-80 max-md:h-56 bg-base-300 border-b border-l border-base-content/40 touch-pan-y outline-offset-4"
            , attribute "role" "group"
            , attribute "aria-label" "Progress Timeline"
            , tabindex 0
            , on "pointermove" (Decode.map point (pointedYear first span))
            , on "pointerdown" (Decode.map point (pointedYear first span))
            , on "pointerleave" (Decode.succeed (change { state | pointed = Nothing }))
            , onBlur (change { state | pointed = Nothing })
            , preventDefaultOn "keydown"
                (Decode.field "key" Decode.string
                    |> Decode.andThen moveNamed
                    |> Decode.map
                        (\move ->
                            ( point
                                (case ( move, pointed ) of
                                    ( Earlier, Just year ) ->
                                        year - 1

                                    ( Later, Just year ) ->
                                        year + 1

                                    ( _, Nothing ) ->
                                        turn.year
                                )
                            , True
                            )
                        )
                )
            ]
            (List.concat
                [ List.map
                    (\amount ->
                        div [ class "absolute inset-x-0 border-t border-base-content/10 pointer-events-none", style "top" (percent (top amount)) ]
                            [ div [ class "absolute right-full pr-2 -translate-y-1/2 text-xs opacity-70 tabular-nums" ] [ text (number amount) ] ]
                    )
                    amountLabels
                , List.indexedMap
                    (\index year ->
                        div
                            [ class "absolute top-full pt-1 -translate-x-1/2 text-xs opacity-70 tabular-nums pointer-events-none"
                            , classList [ ( "max-md:hidden", modBy 2 index == 1 && List.length yearLabels > 6 ) ]
                            , style "left" (percent (left year))
                            ]
                            [ text (String.fromInt year) ]
                    )
                    yearLabels
                , [ svg
                        [ Svg.Attributes.class "absolute inset-0 w-full h-full overflow-visible pointer-events-none"
                        , Svg.Attributes.viewBox "0 0 100 100"
                        , Svg.Attributes.preserveAspectRatio "none"
                        , attribute "aria-hidden" "true"
                        ]
                        (List.map (\series -> line series (path series.points)) (List.reverse shown))
                  ]
                , case pointed of
                    Just year ->
                        [ div [ class "absolute inset-y-0 border-l border-base-content/60 pointer-events-none", style "left" (percent (left year)) ] []
                        , readout (left year) year shown
                        ]

                    Nothing ->
                        []
                ]
            )
        ]


{-| The values of a year, on the side that has more room.
-}
readout : Float -> Int -> List Series -> Html msg
readout left year list =
    div
        [ class "absolute top-2 z-10 rounded bg-base-200 border border-base-content/20 px-3 py-2 text-sm whitespace-nowrap pointer-events-none"
        , attribute "role" "status"
        , if left > 50 then
            style "right" ("calc(" ++ String.fromFloat (100 - left) ++ "% + 8px)")

          else
            style "left" ("calc(" ++ String.fromFloat left ++ "% + 8px)")
        ]
        (div [ class "opacity-70" ] [ text ("Year: " ++ String.fromInt year) ]
            :: List.filterMap
                (\series ->
                    amountIn year series
                        |> Maybe.map
                            (\amount ->
                                div [ class "flex items-center gap-2" ]
                                    [ key series
                                    , span [ class "font-bold tabular-nums" ] [ text (number amount) ]
                                    , span [ class "opacity-70" ] [ text series.player.name ]
                                    ]
                            )
                )
                list
        )


amountIn : Int -> Series -> Maybe Int
amountIn year { points } =
    points |> List.filter (\( known, _ ) -> known == year) |> List.head |> Maybe.map Tuple.second


{-| The keys go over the years.
-}
type Move
    = Earlier
    | Later


moveNamed : String -> Decode.Decoder Move
moveNamed name =
    case name of
        "ArrowLeft" ->
            Decode.succeed Earlier

        "ArrowRight" ->
            Decode.succeed Later

        _ ->
            Decode.fail "another key"


{-| The labels do not catch the pointer, so the offset is always from the chart.
-}
pointedYear : Int -> Int -> Decode.Decoder Int
pointedYear first span =
    Decode.map2
        (\x width -> first + round (x / max 1 width * toFloat span))
        (Decode.field "offsetX" Decode.float)
        (Decode.at [ "currentTarget", "clientWidth" ] Decode.float)


{-| The same numbers, the last year first.
-}
timelineTable : List Series -> Html msg
timelineTable list =
    let
        known =
            list |> List.concatMap (.points >> List.map Tuple.first) |> List.sort |> List.foldr unique []
    in
    div [ class "overflow-x-auto" ]
        [ table [ class "table table-xs w-auto whitespace-nowrap" ]
            [ thead [] [ tr [] (th [ scope "col" ] [ text "Year" ] :: List.map (\{ player } -> th [ scope "col", class "text-right" ] [ text player.name ]) list) ]
            , tbody []
                (known
                    |> List.reverse
                    |> List.map
                        (\year ->
                            tr []
                                (th [ scope "row", class "font-normal opacity-70" ] [ text (String.fromInt year) ]
                                    :: List.map (\series -> td [ class "text-right tabular-nums" ] [ text (amountIn year series |> Maybe.map number |> Maybe.withDefault "") ]) list
                                )
                        )
                )
            ]
        ]


unique : Int -> List Int -> List Int
unique year list =
    if List.head list == Just year then
        list

    else
        year :: list
