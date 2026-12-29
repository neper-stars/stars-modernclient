module Race exposing (oddsText, view)

{-| "View Race" of the original (RaceWizardDlg1 to 6 in raceui.c): its six pages, side by side. As there, the choices that the
player did not make are shown too.
-}

import Dict
import Format exposing (number)
import Html exposing (Html, dd, div, dl, dt, h1, input, label, li, p, span, table, tbody, td, text, th, tr, ul)
import Html.Attributes exposing (attribute, checked, class, classList, disabled, scope, style, type_)
import Pane
import Turn exposing (Race, Range, ResearchCost(..), Trait, Turn)


view : Turn -> Html msg
view turn =
    let
        race =
            turn.race

        page content =
            div [ class "break-inside-avoid pb-3 flex flex-col gap-2" ] content
    in
    div [ class "h-full overflow-auto bg-base-100 p-4 text-sm" ]
        [ div [ class "mx-auto max-w-xl md:max-w-5xl 2xl:max-w-[100rem]" ]
            [ div [ class "flex flex-wrap gap-4 items-start justify-between pb-3" ]
                [ div []
                    [ h1 [ class "text-xl font-bold pb-1" ] [ text "View Race" ]
                    , dl [ class "grid grid-cols-[auto_1fr] gap-x-2 gap-y-1" ]
                        (List.concatMap (\( title, value ) -> [ dt [ class "text-right opacity-80" ] [ text title ], dd [ class "font-bold" ] [ text value ] ])
                            (( "Race Name:", race.name )
                                :: ( "Plural Race Name:", race.pluralName )
                                :: (if race.leftoverPoints == "" then
                                        []

                                    else
                                        [ ( "Spend up to 50 leftover advantage points on:", race.leftoverPoints ) ]
                                   )
                            )
                        )
                    ]
                , div [ class "border-4 border-double border-base-content/50 px-3 py-1 flex items-center gap-3" ]
                    [ span [ class "w-min" ] [ text "Advantage Points\u{00A0}Left" ]
                    , span [ class "text-2xl tabular-nums" ] [ text (number race.advantagePoints) ]
                    ]
                ]
            , div [ class "gap-4 md:columns-2 2xl:columns-3" ]
                [ page
                    [ Pane.box "Primary Racial Trait" [ options "radio" [ race.primaryTrait.name ] primaryTraits ]
                    , Pane.box "Description of Trait" [ p [] [ text race.primaryTrait.text ] ]
                    ]
                , page
                    [ Pane.box "Lesser Racial Traits"
                        (options "checkbox" (List.map .name race.lesserTraits) lesserTraits
                            :: List.map viewTrait race.lesserTraits
                        )
                    ]
                , page [ Pane.box "Habitability" (viewHabitability race) ]
                , page [ Pane.box "Planetary Production" [ ul [ class "flex flex-col gap-1" ] (List.map (li []) (production race)) ] ]
                , page [ Pane.box "Research" (viewResearch turn) ]
                ]
            ]
        ]


{-| In the order of the original: the second column follows the first.
-}
primaryTraits : List String
primaryTraits =
    [ "Hyper-Expansion", "Super Stealth", "War Monger", "Claim Adjuster", "Inner-Strength", "Space Demolition", "Packet Physics", "Interstellar Traveler", "Alternate Reality", "Jack of All Trades" ]


lesserTraits : List String
lesserTraits =
    [ "Improved Fuel Efficiency", "Total Terraforming", "Advanced Remote Mining", "Improved Starbases", "Generalized Research", "Ultimate Recycling", "Mineral Alchemy", "No Ram Scoop Engines", "Cheap Engines", "Only Basic Remote Mining", "No Advanced Scanners", "Low Starting Population", "Bleeding Edge Technology", "Regenerating Shields" ]


{-| All the choices, in two columns, with those of the player.
-}
options : String -> List String -> List String -> Html msg
options kind chosen all =
    let
        half =
            (List.length all + 1) // 2

        column part =
            div [] (List.map (\name -> option kind (List.member name chosen) name) part)
    in
    div [ class "grid grid-cols-2 gap-x-3" ] [ column (List.take half all), column (List.drop half all) ]


{-| A choice that cannot be changed. Those that the player did not make are darker.
-}
option : String -> Bool -> String -> Html msg
option kind chosen name =
    label [ class "flex gap-2 items-center py-0.5", classList [ ( "opacity-60", not chosen ), ( "font-bold", chosen ) ] ]
        [ input
            [ type_ kind
            , class "shrink-0 disabled:opacity-100"
            , classList [ ( "radio radio-xs", kind == "radio" ), ( "checkbox checkbox-xs", kind == "checkbox" ) ]
            , checked chosen
            , disabled True
            ]
            []
        , text name
        ]


highlight : String -> Html msg
highlight content =
    span [ class "font-bold" ] [ text content ]


viewTrait : Trait -> Html msg
viewTrait trait =
    div [ class "pt-2" ] [ Pane.box trait.name [ p [] [ text trait.text ] ] ]


viewHabitability : Race -> List (Html msg)
viewHabitability race =
    [ table [ class "w-full" ]
        [ tbody []
            [ viewRange "Gravity" "bg-blue-700" Format.gravity race.gravity
            , viewRange "Temperature" "bg-red-800" Format.temperature race.temperature
            , viewRange "Radiation" "bg-green-700" Format.radiation race.radiation
            ]
        ]
    , p [ class "pt-2" ] [ text "Maximum colonist growth rate per year: ", highlight (number race.growth ++ "%") ]
    , p [ class "pt-1" ] [ text (oddsText race.habitableOdds) ]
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
        [ th [ scope "row", class "font-normal text-right w-0" ] [ text name ]
        , td [ class "px-2 py-1" ] [ div [ class "relative h-5 bg-black", attribute "aria-hidden" "true" ] [ bar ] ]
        , td [ class "w-0 text-center sm:whitespace-nowrap" ] [ text limits ]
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
        , if race.factories == Nothing then
            []

          else
            [ [ option "checkbox" race.cheapFactories "Factories cost 1kT less of Germanium to build" ] ]
        , race.mines
            |> Maybe.map (\made -> installation " produce up to " "kT" made { title = "Mines", plural = "mines", made = " of each mineral every year." })
            |> Maybe.withDefault []
        ]


viewResearch : Turn -> List (Html msg)
viewResearch { race, research } =
    let
        field { name } =
            Pane.box (Format.field name ++ " Research")
                [ div []
                    (List.map (\cost -> option "radio" (Dict.get name race.researchCosts == Just cost) (costText cost))
                        [ CostsExtra, CostsStandard, CostsLess ]
                    )
                ]

        half =
            List.length research.fields // 2

        column part =
            div [ class "flex flex-col gap-1 min-w-0" ] (List.map field part)

        -- What it would be, for a race that did not choose it
        start =
            if race.expensiveFieldsStartAt > 0 then
                race.expensiveFieldsStartAt

            else if race.primaryTrait.name == "Jack of All Trades" then
                4

            else
                3
    in
    [ div [ class "grid grid-cols-2 gap-x-3" ] [ column (List.take half research.fields), column (List.drop half research.fields) ]
    , div [ class "pt-2" ] [ option "checkbox" (race.expensiveFieldsStartAt > 0) ("All 'Costs 75% extra' research fields start at Tech " ++ number start) ]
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
