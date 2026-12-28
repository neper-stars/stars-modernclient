module Parameters exposing (view)

{-| The dialog "View Game Parameters" of the original: what was chosen when the game was created.
-}

import Dialog
import Html exposing (Html, button, div, h3, li, span, text, ul)
import Html.Attributes exposing (attribute, class, classList, type_)
import Html.Events exposing (onClick)
import Pane
import Scores
import Turn exposing (Turn)


view : msg -> Turn -> Html msg
view close turn =
    let
        { parameters, victory } =
            turn

        chosen isChosen name =
            li [ class "flex gap-2", classList [ ( "opacity-50", not isChosen ) ] ]
                [ span [ class "w-4 shrink-0", attribute "aria-hidden" "true" ]
                    [ text
                        (if isChosen then
                            "✓"

                         else
                            ""
                        )
                    ]
                , text name
                , span [ class "sr-only" ]
                    [ text
                        (if isChosen then
                            "Yes"

                         else
                            "No"
                        )
                    ]
                ]
    in
    Dialog.view { title = "View Game Parameters", cancel = close }
        [ div [ class "grid gap-x-8 gap-y-4 items-start sm:grid-cols-2" ]
            [ Pane.rows
                [ ( "Game Name:", turn.game )
                , ( "Universe Size", parameters.universeSize )
                , ( "Density", parameters.density )
                , ( "Player Positions", parameters.playerPositions )
                ]
            , ul []
                [ chosen parameters.maximumMinerals "Beginner: Maximum Minerals"
                , chosen parameters.slowerTech "Slower Tech Advances"
                , chosen parameters.acceleratedPlay "Accelerated BBS Play"
                , chosen parameters.noRandomEvents "No Random Events"
                , chosen parameters.computersAllied "Computer Players Form Alliances"
                , chosen parameters.publicScores "Public Player Scores"
                , chosen parameters.galaxyClumping "Galaxy Clumping"
                ]
            , div [ class "sm:col-span-2" ]
                [ h3 [ class "font-bold" ] [ text "Victory is declared when a player:" ]
                , ul [] (List.map (\condition -> chosen condition.chosen (Scores.conditionText condition)) victory.conditions)
                ]
            ]
        , div [ class "flex justify-end" ] [ button [ type_ "button", class "btn btn-sm", onClick close ] [ text "Close" ] ]
        ]
