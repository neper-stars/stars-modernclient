module Relations exposing (view)

{-| How the player treats the others (RelationsDlg in battleui.c of the original): what they choose is ordered at once.
-}

import Dialog
import Html exposing (Html, button, div, fieldset, input, label, legend, text)
import Html.Attributes exposing (checked, class, disabled, name, type_)
import Html.Events exposing (onCheck, onClick)
import Turn exposing (Relation(..), Relationship, Turn)


{-| `set` is Nothing when the player cannot give orders.
-}
view : { set : Maybe (Relationship -> msg), close : msg } -> Turn -> Html msg
view { set, close } turn =
    let
        choice present ( relation, words ) =
            label [ class "flex gap-2 items-center cursor-pointer py-1" ]
                [ input
                    [ type_ "radio"
                    , name ("relation-" ++ String.fromInt present.player)
                    , class "radio radio-sm"
                    , checked (present.relation == relation)
                    , set |> Maybe.map (\toMsg -> onCheck (\_ -> toMsg { present | relation = relation })) |> Maybe.withDefault (disabled True)
                    ]
                    []
                , text words
                ]

        row present =
            fieldset [ class "flex flex-wrap gap-x-6 sm:grid sm:grid-cols-[1fr_auto_auto_auto]" ]
                (legend [ class "sm:contents max-sm:w-full font-bold" ] [ text (Turn.playerName turn present.player) ]
                    :: List.map (choice present) [ ( Friend, "Friend" ), ( Neutral, "Neutral" ), ( Enemy, "Enemy" ) ]
                )
    in
    Dialog.view { title = "Player Relations", cancel = close }
        [ div [ class "flex flex-col gap-3" ] (List.map row turn.diplomacy.relations)
        , div [ class "flex justify-end" ] [ button [ type_ "button", class "btn btn-sm btn-primary", onClick close ] [ text "Close" ] ]
        ]
