module Research exposing (Decision(..), benefits, decide, timeText, view)

{-| The research dialog of the original (DrawResearchDlg in researchui.c): the fields and what the chosen one brings at the
left, what it costs and the budget at the right.
-}

import Dict
import Format exposing (number)
import Html exposing (Attribute, Html, dd, div, dl, dt, fieldset, input, label, legend, li, option, p, select, table, tbody, td, text, th, thead, tr, ul)
import Html.Attributes exposing (attribute, checked, class, classList, disabled, for, id, name, scope, selected, type_, value)
import Html.Events exposing (on, onCheck, onInput, targetValue)
import Json.Decode as Decode
import Order
import Turn exposing (ResearchField, ResearchStatus, Technology, Turn)


{-| `technology` and `trait` make something that explains itself. `order` is Nothing when the player cannot change anything.
-}
type alias Config msg =
    { technology : String -> List (Html msg) -> Html msg
    , trait : String -> String -> List (Html msg) -> Html msg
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


view : Config msg -> Turn -> Html msg
view config { research, technologies } =
    div [ class "h-full overflow-auto bg-base-100 p-4" ]
        [ div [ class "mx-auto max-w-3xl grid gap-x-4 gap-y-2 md:grid-cols-[2fr_3fr] items-start text-sm" ]
            [ div [ class "flex flex-col gap-2 min-w-0" ]
                [ box "Technology Status" [ viewStatus config research ]
                , box "Expected Research Benefits" [ viewBenefits config research technologies ]
                ]
            , div [ class "flex flex-col gap-2 min-w-0" ]
                [ box "Currently Researching" (viewCurrent config research)
                , box "Resource Allocation" [ viewAllocation config research ]
                , viewTraits config research
                ]
            ]
        ]


box : String -> List (Html msg) -> Html msg
box title content =
    fieldset [ class "border border-base-content/25 px-3 pt-1 pb-3 min-w-0" ] (legend [ class "px-1 font-bold" ] [ text title ] :: content)


{-| Without a decision to give, nothing changes.
-}
deciding : Config msg -> ((Decision -> msg) -> Attribute msg) -> Attribute msg
deciding { order } change =
    order |> Maybe.map change |> Maybe.withDefault (disabled True)


viewStatus : Config msg -> ResearchStatus -> Html msg
viewStatus config research =
    let
        row field =
            tr []
                [ th [ scope "row", class "font-normal text-left" ]
                    [ label [ class "flex gap-2 items-center py-0.5 pointer-coarse:py-2 cursor-pointer" ]
                        [ input
                            [ type_ "radio"
                            , name "field"
                            , class "radio radio-xs"
                            , checked (field.name == research.current)
                            , deciding config (\toMsg -> onCheck (\_ -> toMsg (Current field.name)))
                            ]
                            []
                        , text (Format.field field.name)
                        ]
                    ]
                , td [ class "text-center tabular-nums" ] [ text (number field.level) ]
                ]
    in
    table [ class "w-full" ]
        [ thead [ class "border-b border-base-content/50" ]
            [ tr [ class "align-bottom" ]
                [ th [ scope "col", class "font-normal text-left pl-6" ] [ text "Field Of Study" ]
                , th [ scope "col", class "font-normal text-center w-16" ] [ text "Current Level" ]
                ]
            ]
        , tbody [] (List.map row research.fields)
        ]


{-| The colors of the original: green for the next level, blue for 2 to 4 levels.
-}
viewBenefits : Config msg -> ResearchStatus -> List Technology -> Html msg
viewBenefits config research technologies =
    ul [ class "min-h-24" ]
        (benefits research.fields research.current technologies
            |> List.map
                (\benefit ->
                    li [ classList [ ( "text-success", benefit.away == 1 ), ( "text-info", benefit.away >= 2 && benefit.away <= 4 ) ] ]
                        [ config.technology benefit.name [ text benefit.name ] ]
                )
        )


viewCurrent : Config msg -> ResearchStatus -> List (Html msg)
viewCurrent config research =
    let
        choice next =
            option [ value next, selected (next == research.next) ] [ text (Format.field next) ]
    in
    case research.fields |> List.filter (\field -> field.name == research.current) |> List.head of
        Just field ->
            [ p [ class "text-center pb-1" ] [ text (Format.field field.name ++ ", Tech Level " ++ number (field.level + 1)) ]
            , amounts
                [ ( text "Resources needed to complete:", text (neededText field) )
                , ( text "Estimated time to completion:", text (timeText field) )
                , ( label [ for "research-next" ] [ text "Next field to research:" ]
                  , select [ id "research-next", class "select select-xs w-auto", deciding config (\toMsg -> onInput (Next >> toMsg)) ]
                        (List.map choice ("same" :: "lowest" :: List.map .name research.fields))
                  )
                ]
            ]

        Nothing ->
            []


viewAllocation : Config msg -> ResearchStatus -> Html msg
viewAllocation config research =
    let
        -- When the player is done typing, not at each digit
        typed toMsg =
            on "change" (targetValue |> Decode.map (\one -> String.toInt one |> Maybe.map (clamp 0 100) |> Maybe.withDefault research.percent |> Percent |> toMsg))
    in
    amounts
        [ ( text "Annual resources from all planets:", text (number research.resources) )
        , ( text "Total resources spent on research last year:", text (number research.lastYear) )
        , ( label [ for "research-percent" ] [ text "Resources budgeted for research:" ]
          , div []
                [ input
                    [ id "research-percent"
                    , type_ "number"
                    , Html.Attributes.min "0"
                    , Html.Attributes.max "100"
                    , class "input input-xs w-14 px-1"
                    , value (String.fromInt research.percent)
                    , deciding config typed
                    ]
                    []
                , text " %"
                ]
          )
        , ( text "Next year's projected research budget:", text (number research.budget) )
        ]


{-| Each label against its value.
-}
amounts : List ( Html msg, Html msg ) -> Html msg
amounts list =
    dl [ class "grid grid-cols-[1fr_minmax(7.5rem,auto)] items-center gap-x-2 gap-y-1" ]
        (List.concatMap (\( title, amount ) -> [ dt [ class "text-right opacity-80" ] [ title ], dd [ class "tabular-nums" ] [ amount ] ]) list)


viewTraits : Config msg -> ResearchStatus -> Html msg
viewTraits config research =
    let
        trait ( has, title, explanation ) =
            if has then
                Just (p [] [ config.trait title explanation [ text ("Your race has " ++ title) ] ])

            else
                Nothing
    in
    div [ attribute "class" "px-1 empty:hidden" ]
        (List.filterMap trait
            [ ( research.generalized, "Generalized Research", "Your race takes a holistic approach to research. Only half of the resources dedicated to research will be applied to the current field of research; however, 15% of the total will be applied to all other fields." )
            , ( research.bleedingEdge, "Bleeding Edge Technology", "New techs initially cost twice as much to build. As soon as you exceed all of the tech requirements by one level, the cost drops back to normal. Miniaturization occurs at 5% a level and pegs at 80%." )
            ]
        )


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
