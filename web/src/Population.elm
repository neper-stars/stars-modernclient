module Population exposing (describe)

{-| What the original says of the population of a planet (PtDisplayPlanetPopInfo in popup.c). The deaths of the next year are
those of craig-stars, because the original leaves them out.
-}

import Format exposing (number)
import Turn exposing (Planet, Turn)


{-| One sentence each. There is nothing to say of a planet that was never scanned.
-}
describe : Turn -> Planet -> List String
describe turn planet =
    case planet.value of
        Nothing ->
            []

        Just value ->
            List.filterMap identity
                (if planet.owner == Just turn.player then
                    [ Just ("Your population on " ++ planet.name ++ " is " ++ number planet.population ++ ".")
                    , if value < 0 then
                        Just (killed planet value ++ "your colonists each turn.")

                      else if planet.maxPopulation > 0 then
                        Just (planet.name ++ " will support a population of up to " ++ number planet.maxPopulation ++ " of your colonists.")

                      else
                        Nothing
                    , planet.economy |> Maybe.andThen (\{ growth } -> nextYear planet growth)
                    ]

                 else
                    [ Just
                        (if planet.owner == Nothing then
                            planet.name ++ " is uninhabited."

                         else
                            "The enemy population on " ++ planet.name ++ " is approximately " ++ number planet.population ++ "."
                        )
                    , if value < 0 then
                        Just (killed planet value ++ "all colonists you settle on it every turn.")

                      else if planet.maxPopulation > 0 then
                        Just ("If you were to colonize " ++ planet.name ++ ", it would support up to " ++ number planet.maxPopulation ++ " of your colonists.")

                      else
                        Nothing
                    , planet.defensesSeen
                        |> Maybe.map
                            (\coverage ->
                                if coverage == 0 then
                                    planet.name ++ " appears to have no planetary defenses."

                                else
                                    planet.name ++ " has planetary defenses with approximately " ++ String.fromInt coverage ++ "% coverage."
                            )
                    ]
                )


killed : Planet -> Int -> String
killed { name } value =
    name ++ " will kill off approximately " ++ String.fromInt (-value // 10) ++ "." ++ String.fromInt (modBy 10 -value) ++ "% of "


nextYear : Planet -> Int -> Maybe String
nextYear { name, population, maxPopulation } growth =
    if growth < 0 then
        Just ("Approximately " ++ number -growth ++ " of your colonists will die next year.")

    else if population >= maxPopulation then
        Nothing

    else if growth == 0 then
        Just ("Your population on " ++ name ++ " will not grow next year.")

    else
        Just ("Your population on " ++ name ++ " will grow by " ++ number growth ++ " to " ++ number (population + growth) ++ " next year.")
