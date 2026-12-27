module MergeFleets exposing (Msg, State, init, orders, update, view)

{-| Fleets of the same place that become one (MergeFleetsDlg in ship2ui.c of the original).
-}

import Dialog
import Html exposing (Html, button, div, input, label, li, p, text, ul)
import Html.Attributes exposing (checked, class, type_)
import Html.Events exposing (onCheck, onClick)
import Order exposing (Order)
import Set exposing (Set)
import Turn exposing (Fleet, Turn)


type alias State =
    { into : Fleet
    , others : List Fleet
    , chosen : Set Int
    }


type Msg
    = Choose Int Bool
    | ChooseAll
    | ChooseNone


{-| Nothing when the fleet is alone. With only one other fleet, there is nothing to choose.
-}
init : Turn -> Fleet -> Maybe State
init turn fleet =
    case candidates turn fleet of
        [] ->
            Nothing

        [ only ] ->
            Just { into = fleet, others = [ only ], chosen = Set.singleton only.number }

        others ->
            Just { into = fleet, others = others, chosen = Set.empty }


candidates : Turn -> Fleet -> List Fleet
candidates turn fleet =
    turn.fleets |> List.filter (\other -> other.owner == turn.player && other.position == fleet.position && other.number /= fleet.number)


update : Msg -> State -> State
update msg state =
    case msg of
        Choose number True ->
            { state | chosen = Set.insert number state.chosen }

        Choose number False ->
            { state | chosen = Set.remove number state.chosen }

        ChooseAll ->
            { state | chosen = state.others |> List.map .number |> Set.fromList }

        ChooseNone ->
            { state | chosen = Set.empty }


orders : State -> List Order
orders { into, chosen } =
    if Set.isEmpty chosen then
        []

    else
        [ Order.MergeFleets { into = into.number, fleets = Set.toList chosen } ]


type alias Config msg =
    { change : Msg -> msg
    , ok : msg
    , cancel : msg
    }


view : Config msg -> State -> Html msg
view { change, ok, cancel } state =
    let
        -- The original marks the fleets that go somewhere
        line fleet =
            li []
                [ label [ class "flex gap-2 items-center px-2 py-0.5 cursor-pointer" ]
                    [ input [ type_ "checkbox", class "checkbox checkbox-sm", checked (Set.member fleet.number state.chosen), onCheck (Choose fleet.number >> change) ] []
                    , text
                        (if List.isEmpty fleet.route then
                            fleet.name

                         else
                            fleet.name ++ " *"
                        )
                    ]
                ]

        command name msg =
            button [ type_ "button", class "btn btn-sm", onClick (change msg) ] [ text name ]
    in
    Dialog.view { title = "Merge Fleets", cancel = cancel }
        [ p [ class "font-bold" ] [ text state.into.name ]
        , p [] [ text "Select the fleets you wish to merge:" ]
        , ul [ class "bg-base-100 max-h-72 overflow-y-auto py-1" ] (List.map line state.others)
        , div [ class "flex gap-2" ] [ command "Select All" ChooseAll, command "Unselect All" ChooseNone ]
        , Dialog.buttons
            { ok =
                if Set.isEmpty state.chosen then
                    Nothing

                else
                    Just ok
            , cancel = cancel
            }
        ]
