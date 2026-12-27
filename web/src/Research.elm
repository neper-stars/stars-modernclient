module Research exposing (State, benefits, fieldText, init, timeText, view)

{-| The research dialog of the original. It gives no orders yet: the player can only look at what each field brings.
-}

import Dict
import Format exposing (number)
import Html exposing (Html, button, div, h2, label, option, p, select, span, table, tbody, td, text, th, thead, tr)
import Html.Attributes exposing (attribute, class, classList, scope, selected, value)
import Html.Events exposing (onClick, onInput)
import Turn exposing (ResearchField, ResearchStatus, Technology, Turn)


{-| The field whose benefits are shown, Nothing for the one that the player researches.
-}
type alias State =
    Maybe String


init : State
init =
    Nothing


{-| `show` is for the name of a technology.
-}
view : { change : State -> msg, show : String -> msg } -> Turn -> State -> Html msg
view config { research, technologies } state =
    div [ class "h-full overflow-auto bg-base-100 p-4" ]
        [ div [ class "grid gap-6 lg:grid-cols-2 max-w-5xl" ]
            [ div [ class "flex flex-col gap-6 min-w-0" ]
                [ section "Technology Status" (viewStatus research)
                , section "Currently Researching" (viewCurrent research)
                , section "Resource Allocation" (viewAllocation research)
                ]
            , section "Expected Research Benefits" (viewBenefits config research technologies (Maybe.withDefault research.current state))
            ]
        ]


section : String -> List (Html msg) -> Html msg
section title content =
    div [ class "flex flex-col gap-2 min-w-0" ] (h2 [ class "font-bold" ] [ text title ] :: content)


viewStatus : ResearchStatus -> List (Html msg)
viewStatus research =
    let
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
                [ th [ scope "row", class "font-normal" ] [ text (fieldText field.name) ]
                , td [ class "text-right" ] [ text (number field.level) ]
                , td [ class "text-right" ] [ text (neededText field) ]
                , td [ class "text-right" ] [ text (timeText field) ]
                ]

        heading name =
            th [ scope "col", class "text-right whitespace-normal" ] [ text name ]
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


viewCurrent : ResearchStatus -> List (Html msg)
viewCurrent research =
    case research.fields |> List.filter (\field -> field.name == research.current) |> List.head of
        Just field ->
            [ p [ class "text-accent" ] [ text (fieldText field.name ++ ", Tech Level " ++ number (field.level + 1)) ]
            , amounts
                [ ( "Resources needed to complete:", neededText field )
                , ( "Estimated time to completion:", timeText field )
                , ( "Next field to research:", nextText research.next )
                ]
            ]

        Nothing ->
            []


viewAllocation : ResearchStatus -> List (Html msg)
viewAllocation research =
    let
        note has name =
            if has then
                p [ class "opacity-70" ] [ text ("Your race has " ++ name) ]

            else
                text ""
    in
    [ amounts
        [ ( "Annual resources from all planets:", number research.resources )
        , ( "Total resources spent on research last year:", number research.lastYear )
        , ( "Resources budgeted for research:", number research.percent ++ "%" )
        , ( "Next year's projected research budget:", number research.budget )
        ]
    , note research.generalized "Generalized Research"
    , note research.bleedingEdge "Bleeding Edge Technology"
    ]


amounts : List ( String, String ) -> Html msg
amounts list =
    Html.dl [ class "grid grid-cols-[1fr_auto] gap-x-4" ]
        (List.concatMap (\( name, amount ) -> [ Html.dt [ class "opacity-70" ] [ text name ], Html.dd [ class "text-right" ] [ text amount ] ]) list)


viewBenefits : { change : State -> msg, show : String -> msg } -> ResearchStatus -> List Technology -> String -> List (Html msg)
viewBenefits { change, show } research technologies shown =
    let
        choice field =
            option [ value field.name, selected (field.name == shown) ] [ text (fieldText field.name) ]

        row { name, level, away } =
            tr
                [ classList [ ( "text-success", away == 1 ), ( "text-info", away >= 2 && away <= 4 ) ] ]
                [ th [ scope "row", class "font-normal" ] [ button [ class "link link-hover", onClick (show name) ] [ text name ] ]
                , td [ class "text-right" ] [ text (number level) ]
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

        present name =
            Dict.get name levels |> Maybe.withDefault 0

        missing technology =
            technology.levels |> Dict.filter (\name level -> level > present name) |> Dict.toList

        benefit technology =
            case missing technology of
                [ ( name, level ) ] ->
                    if name == shown then
                        Just { name = technology.name, level = level, away = level - present name }

                    else
                        Nothing

                _ ->
                    Nothing
    in
    technologies |> List.filter .useful |> List.filterMap benefit |> List.sortBy .away


fieldText : String -> String
fieldText name =
    String.toUpper (String.left 1 name) ++ String.dropLeft 1 name


nextText : String -> String
nextText next =
    case next of
        "same" ->
            "<Same field>"

        "lowest" ->
            "<Lowest field>"

        _ ->
            fieldText next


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
