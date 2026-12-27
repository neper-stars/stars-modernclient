module Race exposing (oddsText, view)

{-| What the race wizard of the original shows of the race of the player, on one page.
-}

import Dict
import Format exposing (number)
import Html exposing (Html, div, h1, h2, h3, li, p, span, table, tbody, td, text, th, tr, ul)
import Html.Attributes exposing (attribute, class, scope, style)
import Research
import Turn exposing (Race, Range, ResearchCost(..), Trait, Turn)


view : Turn -> Html msg
view turn =
    let
        race =
            turn.race
    in
    div [ class "h-full overflow-auto bg-base-100 p-4" ]
        [ div [ class "max-w-5xl flex flex-col gap-6" ]
            [ div [ class "flex flex-wrap gap-x-8 gap-y-2 items-baseline justify-between" ]
                [ div []
                    [ h1 [ class "text-xl font-bold" ] [ text race.name ]
                    , p [ class "opacity-70" ] [ text race.pluralName ]
                    ]
                , div []
                    [ p [] [ text "Advantage Points Left ", highlight (number race.advantagePoints) ]
                    , if race.leftoverPoints == "" then
                        text ""

                      else
                        p [ class "text-sm opacity-70" ] [ text ("Spend up to 50 leftover advantage points on: " ++ race.leftoverPoints) ]
                    ]
                ]
            , div [ class "grid gap-6 lg:grid-cols-2" ]
                [ div [ class "flex flex-col gap-6 min-w-0" ]
                    [ section "Primary Racial Trait" [ viewTrait race.primaryTrait ]
                    , section "Lesser Racial Traits"
                        (if List.isEmpty race.lesserTraits then
                            [ p [] [ text "None" ] ]

                         else
                            List.map viewTrait race.lesserTraits
                        )
                    ]
                , div [ class "flex flex-col gap-6 min-w-0" ]
                    [ section "Habitability" (viewHabitability race)
                    , section "Planetary Production" [ ul [ class "flex flex-col gap-1" ] (List.map (li []) (production race)) ]
                    , section "Research" (viewResearch turn)
                    ]
                ]
            ]
        ]


section : String -> List (Html msg) -> Html msg
section title content =
    div [ class "flex flex-col gap-2" ] (h2 [ class "font-bold opacity-70" ] [ text title ] :: content)


highlight : String -> Html msg
highlight content =
    span [ class "font-bold" ] [ text content ]


viewTrait : Trait -> Html msg
viewTrait trait =
    div []
        [ h3 [ class "font-bold" ] [ text trait.name ]
        , p [ class "opacity-80" ] [ text trait.text ]
        ]


viewHabitability : Race -> List (Html msg)
viewHabitability race =
    [ table [ class "table table-sm" ]
        [ tbody []
            [ viewRange "Gravity" "bg-blue-700" Format.gravity race.gravity
            , viewRange "Temperature" "bg-red-800" Format.temperature race.temperature
            , viewRange "Radiation" "bg-green-700" Format.radiation race.radiation
            ]
        ]
    , p [] [ text "Maximum colonist growth rate per year: ", highlight (number race.growth ++ "%") ]
    , p [] [ text (oddsText race.habitableOdds) ]
    ]


viewRange : String -> String -> (Int -> String) -> Maybe Range -> Html msg
viewRange name color format range =
    let
        ( bar, limits ) =
            case range of
                Just { low, high } ->
                    ( div
                        [ class "absolute inset-y-0"
                        , class color
                        , style "left" (String.fromInt low ++ "%")
                        , style "width" (String.fromInt (high - low) ++ "%")
                        ]
                        []
                    , format low ++ " to " ++ format high
                    )

                Nothing ->
                    ( text "", "Immune" )
    in
    tr []
        [ th [ scope "row", class "font-normal w-0 px-0" ] [ text name ]
        , td [] [ div [ class "relative h-5 bg-black", attribute "aria-hidden" "true" ] [ bar ] ]
        , td [ class "w-0 px-0 text-right sm:whitespace-nowrap" ] [ text limits ]
        ]


{-| How many planets there are for each one where the race can live, 0 when it can live on all.
-}
oddsText : Int -> String
oddsText odds =
    case odds of
        0 ->
            "All planets will be habitable to your race."

        1 ->
            "Virtually all planets will be habitable to your race."

        _ ->
            "You can expect that 1 in " ++ number odds ++ " planets will be habitable to your race."


production : Race -> List (List (Html msg))
production race =
    let
        sentence before value after =
            [ text before, highlight value, text after ]

        installation most unit { output, cost, operated } names =
            [ sentence ("Every 10 " ++ names.plural ++ most) (number output ++ unit) names.made
            , sentence (names.title ++ " require ") (number cost) " resources to build."
            , sentence "Every 10,000 colonists may operate up to " (number operated) (" " ++ names.plural ++ ".")
            ]
    in
    List.concat
        [ if race.energyDivisor > 0 then
            [ sentence "Annual Resources = Planet Value * sqrt(Population * Energy Tech / " (number race.energyDivisor) ")." ]

          else
            [ sentence "One resource is generated each year for every " (number race.colonistsPerResource) " colonists." ]
        , race.factories
            |> Maybe.map (\made -> installation " produce " "" made { title = "Factories", plural = "factories", made = " resources each year." })
            |> Maybe.withDefault []
        , if race.cheapFactories then
            [ [ text "Factories cost 1kT less of Germanium to build" ] ]

          else
            []
        , race.mines
            |> Maybe.map (\made -> installation " produce up to " "kT" made { title = "Mines", plural = "mines", made = " of each mineral every year." })
            |> Maybe.withDefault []
        ]


viewResearch : Turn -> List (Html msg)
viewResearch { race, research } =
    let
        row { name } =
            tr []
                [ th [ scope "row", class "font-normal px-0" ] [ text (Research.fieldText name) ]
                , td [ class "px-0 text-right" ] [ text (Dict.get name race.researchCosts |> Maybe.map costText |> Maybe.withDefault "") ]
                ]
    in
    [ table [ class "table table-sm" ] [ tbody [] (List.map row research.fields) ]
    , if race.expensiveFieldsStartAt > 0 then
        p [] [ text ("All 'Costs 75% extra' research fields start at Tech " ++ number race.expensiveFieldsStartAt) ]

      else
        text ""
    ]


costText : ResearchCost -> String
costText cost =
    case cost of
        CostsExtra ->
            "Costs 75% extra"

        CostsStandard ->
            "Costs standard amount"

        CostsLess ->
            "Costs 50% less"
