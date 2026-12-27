module Research exposing (Decision(..), State, benefits, decide, init, timeText, view)

{-| The research dialog of the original.
-}

import Dict
import Format exposing (number)
import Html exposing (Html, button, div, h2, input, label, option, p, select, span, table, tbody, td, text, th, thead, tr)
import Html.Attributes exposing (attribute, checked, class, classList, disabled, name, scope, selected, type_, value)
import Html.Events exposing (on, onCheck, onClick, onInput, targetValue)
import Json.Decode as Decode
import Order
import Turn exposing (ResearchField, ResearchStatus, Technology, Turn)


{-| The field whose benefits are shown, Nothing for the one that the player researches.
-}
type alias State =
    Maybe String


init : State
init =
    Nothing


{-| `show` is for the name of a technology, and `order` is Nothing when the player cannot change anything.
-}
type alias Config msg =
    { change : State -> msg
    , show : String -> msg
    , order : Maybe (Decision -> msg)
    }


{-| One choice, and not all of them: the player can make another one before the screen shows this one.
-}
type Decision
    = Percent Int
    | Current String
    | Next String


decide : Decision -> ResearchStatus -> Order.Research
decide decision { percent, current, next } =
    let
        present =
            { percent = percent, current = current, next = next }
    in
    case decision of
        Percent new ->
            { present | percent = new }

        Current field ->
            { present | current = field }

        Next field ->
            { present | next = field }


view : Config msg -> Turn -> State -> Html msg
view config { research, technologies } state =
    div [ class "h-full overflow-auto bg-base-100 p-4" ]
        [ div [ class "grid gap-6 lg:grid-cols-2 max-w-5xl" ]
            [ div [ class "flex flex-col gap-6 min-w-0" ]
                [ section "Technology Status" (viewStatus config research)
                , section "Currently Researching" (viewCurrent config research)
                , section "Resource Allocation" (viewAllocation config research)
                ]
            , section "Expected Research Benefits" (viewBenefits config research technologies (Maybe.withDefault research.current state))
            ]
        ]


section : String -> List (Html msg) -> Html msg
section title content =
    div [ class "flex flex-col gap-2 min-w-0" ] (h2 [ class "font-bold" ] [ text title ] :: content)


viewStatus : Config msg -> ResearchStatus -> List (Html msg)
viewStatus { order } research =
    let
        choice field =
            label [ class "flex gap-2 items-center cursor-pointer" ]
                [ input
                    [ type_ "radio"
                    , name "field"
                    , class "radio radio-sm"
                    , checked (field.name == research.current)
                    , case order of
                        Just toMsg ->
                            onCheck (\_ -> toMsg (Current field.name))

                        Nothing ->
                            disabled True
                    ]
                    []
                , text (Format.field field.name)
                ]

        row field =
            tr
                [ classList [ ( "text-accent", field.name == research.current ) ]
                , attribute "aria-current"
                    (if field.name == research.current then
                        "true"

                     else
                        "false"
                    )
                ]
                [ th [ scope "row", class "font-normal" ] [ choice field ]
                , td [ class "text-right" ] [ text (number field.level) ]
                , td [ class "text-right" ] [ text (neededText field) ]
                , td [ class "text-right" ] [ text (timeText field) ]
                ]

        heading title =
            th [ scope "col", class "text-right whitespace-normal" ] [ text title ]
    in
    [ table [ class "table table-sm max-sm:table-xs" ]
        [ thead []
            [ tr []
                [ th [ scope "col" ] [ text "Field Of Study" ]
                , heading "Current Level"
                , heading "Resources needed to complete"
                , heading "Estimated time to completion"
                ]
            ]
        , tbody [] (List.map row research.fields)
        ]
    ]


viewCurrent : Config msg -> ResearchStatus -> List (Html msg)
viewCurrent { order } research =
    let
        choice next =
            option [ value next, selected (next == research.next) ] [ text (Format.field next) ]
    in
    case research.fields |> List.filter (\field -> field.name == research.current) |> List.head of
        Just field ->
            [ p [ class "text-accent" ] [ text (Format.field field.name ++ ", Tech Level " ++ number (field.level + 1)) ]
            , amounts
                [ ( "Resources needed to complete:", neededText field )
                , ( "Estimated time to completion:", timeText field )
                ]
            , label [ class "flex justify-between items-center gap-4" ]
                [ span [ class "opacity-70" ] [ text "Next field to research:" ]
                , select
                    [ class "select select-sm w-auto"
                    , case order of
                        Just toMsg ->
                            onInput (Next >> toMsg)

                        Nothing ->
                            disabled True
                    ]
                    (List.map choice ("same" :: "lowest" :: List.map .name research.fields))
                ]
            ]

        Nothing ->
            []


viewAllocation : Config msg -> ResearchStatus -> List (Html msg)
viewAllocation { order } research =
    let
        note has trait =
            if has then
                p [ class "opacity-70" ] [ text ("Your race has " ++ trait) ]

            else
                text ""
    in
    [ amounts
        [ ( "Annual resources from all planets:", number research.resources )
        , ( "Total resources spent on research last year:", number research.lastYear )
        , ( "Next year's projected research budget:", number research.budget )
        ]
    , label [ class "flex justify-between items-center gap-4" ]
        [ span [ class "opacity-70" ] [ text "Resources budgeted for research:" ]
        , span []
            [ input
                [ type_ "number"
                , Html.Attributes.min "0"
                , Html.Attributes.max "100"
                , class "input input-sm w-20 text-right"
                , value (String.fromInt research.percent)
                , case order of
                    Just toMsg ->
                        -- When the player is done typing, not at each digit
                        on "change" (targetValue |> Decode.map (\typed -> String.toInt typed |> Maybe.map (clamp 0 100) |> Maybe.withDefault research.percent |> Percent |> toMsg))

                    Nothing ->
                        disabled True
                ]
                []
            , text " %"
            ]
        ]
    , note research.generalized "Generalized Research"
    , note research.bleedingEdge "Bleeding Edge Technology"
    ]


amounts : List ( String, String ) -> Html msg
amounts list =
    Html.dl [ class "grid grid-cols-[1fr_auto] gap-x-4" ]
        (List.concatMap (\( title, amount ) -> [ Html.dt [ class "opacity-70" ] [ text title ], Html.dd [ class "text-right" ] [ text amount ] ]) list)


viewBenefits : Config msg -> ResearchStatus -> List Technology -> String -> List (Html msg)
viewBenefits { change, show } research technologies shown =
    let
        choice field =
            option [ value field.name, selected (field.name == shown) ] [ text (Format.field field.name) ]

        row benefit =
            tr
                [ classList [ ( "text-success", benefit.away == 1 ), ( "text-info", benefit.away >= 2 && benefit.away <= 4 ) ] ]
                [ th [ scope "row", class "font-normal" ] [ button [ class "link link-hover", onClick (show benefit.name) ] [ text benefit.name ] ]
                , td [ class "text-right" ] [ text (number benefit.level) ]
                ]
    in
    [ label [ class "flex gap-2 items-center" ]
        [ span [ class "opacity-70" ] [ text "Field Of Study" ]
        , select [ class "select select-sm w-auto", onInput (Just >> change) ] (List.map choice research.fields)
        ]
    , table [ class "table table-xs" ]
        [ thead [] [ tr [] [ th [ scope "col" ] [ text "Technology" ], th [ scope "col", class "text-right" ] [ text "Level" ] ] ]
        , tbody [] (List.map row (benefits research.fields shown technologies))
        ]
    ]


{-| What the player gets with more levels in this field alone, the nearest first. `level` is the one that it needs, and
`away` how many levels are missing.
-}
benefits : List ResearchField -> String -> List Technology -> List { name : String, level : Int, away : Int }
benefits fields shown technologies =
    let
        levels =
            fields |> List.map (\field -> ( field.name, field.level )) |> Dict.fromList

        present field =
            Dict.get field levels |> Maybe.withDefault 0

        missing technology =
            technology.levels |> Dict.filter (\field level -> level > present field) |> Dict.toList

        benefit technology =
            case missing technology of
                [ ( field, level ) ] ->
                    if field == shown then
                        Just { name = technology.name, level = level, away = level - present field }

                    else
                        Nothing

                _ ->
                    Nothing
    in
    technologies |> List.filter .useful |> List.filterMap benefit |> List.sortBy .away


neededText : ResearchField -> String
neededText { needed } =
    needed |> Maybe.map number |> Maybe.withDefault "Maxed Out"


timeText : ResearchField -> String
timeText { needed, years } =
    case ( needed, years ) of
        ( Nothing, _ ) ->
            "Maxed Out"

        ( _, Nothing ) ->
            "Never"

        ( _, Just 1 ) ->
            "1 year"

        ( _, Just many ) ->
            number many ++ " years"
