module Pane exposing (Bar, cargoGauge, fuelGauge, gauge, mineralColor, rows, section)

{-| What the command pane and the summary draw in the same way.
-}

import Format exposing (number)
import Html exposing (Html, dd, div, dl, dt, h3, span, text)
import Html.Attributes exposing (attribute, class, style)
import Turn exposing (CargoKind(..), Fleet)


section : String -> Html msg -> Html msg
section title content =
    div []
        [ h3 [ class "font-bold opacity-70" ] [ text title ]
        , content
        ]


rows : List ( String, String ) -> Html msg
rows list =
    dl [ class "grid grid-cols-2" ]
        (List.concatMap (\( name, value ) -> [ dt [ class "opacity-70" ] [ text name ], dd [ class "text-right" ] [ text value ] ]) list)


type alias Bar =
    { color : String, amount : Int }


{-| Bars one after the other, that fill the gauge when they are `most` together.
-}
gauge : String -> List Bar -> Int -> String -> Html msg
gauge name bars most label =
    let
        width { color, amount } =
            div [ class "h-full", class color, style "width" (String.fromFloat (100 * toFloat amount / toFloat (max 1 most)) ++ "%") ] []
    in
    div [ class "flex gap-2 items-center" ]
        [ span [ class "opacity-70 w-14" ] [ text name ]
        , div [ class "relative grow h-5 bg-black text-sm" ]
            [ div [ class "absolute inset-0 flex overflow-hidden", attribute "aria-hidden" "true" ] (List.map width bars)
            , div [ class "relative text-center text-white" ] [ text label ]
            ]
        ]


{-| Nothing when the player does not know the cargo or the capacity.
-}
fuelGauge : Fleet -> Html msg
fuelGauge fleet =
    case ( fleet.cargo, fleet.orders ) of
        ( Just { fuel }, Just { fuelCapacity } ) ->
            gauge "Fuel" [ { color = "bg-red-700", amount = fuel } ] fuelCapacity (number fuel ++ " of " ++ number fuelCapacity ++ "mg")

        _ ->
            text ""


cargoGauge : Fleet -> Html msg
cargoGauge fleet =
    case ( fleet.cargo, fleet.orders ) of
        ( Just { minerals, colonists }, Just { cargoCapacity } ) ->
            let
                bars =
                    [ { color = mineralColor Ironium, amount = minerals.ironium }
                    , { color = mineralColor Boranium, amount = minerals.boranium }
                    , { color = mineralColor Germanium, amount = minerals.germanium }
                    , { color = mineralColor Colonists, amount = colonists // 100 }
                    ]
            in
            gauge "Cargo" bars cargoCapacity (number (List.sum (List.map .amount bars)) ++ " of " ++ number cargoCapacity ++ "kT")

        _ ->
            text ""


{-| Those of the original, darker for the ones under a white text.
-}
mineralColor : CargoKind -> String
mineralColor kind =
    case kind of
        Ironium ->
            "bg-blue-700"

        Boranium ->
            "bg-green-700"

        Germanium ->
            "bg-yellow-700"

        Colonists ->
            "bg-gray-500"

        Fuel ->
            "bg-red-700"
