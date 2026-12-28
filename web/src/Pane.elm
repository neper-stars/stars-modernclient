module Pane exposing (Bar, cargoGauge, fuelGauge, gauge, mineralColor, mineralText, minerals, rows, rowsOf, scheduleColor, section)

{-| What the command pane and the summary draw in the same way.
-}

import Format exposing (number)
import Html exposing (Html, dd, div, dl, dt, h3, span, text)
import Html.Attributes exposing (attribute, class, style)
import Orders
import Turn exposing (CargoKind(..), Fleet, Production)


section : String -> Html msg -> Html msg
section title content =
    div []
        [ h3 [ class "font-bold opacity-70" ] [ text title ]
        , content
        ]


rows : List ( String, String ) -> Html msg
rows =
    List.map (Tuple.mapBoth text text) >> rowsOf


{-| When some of them are more than words.
-}
rowsOf : List ( Html msg, Html msg ) -> Html msg
rowsOf list =
    dl [ class "grid grid-cols-[auto_1fr] gap-x-2" ]
        (List.concatMap (\( name, value ) -> [ dt [ class "opacity-70" ] [ name ], dd [ class "text-right" ] [ value ] ]) list)


{-| As in the original. `around` can explain an amount.
-}
minerals : (String -> Html msg -> Html msg) -> List ( String, Int ) -> Html msg
minerals around list =
    let
        color name =
            [ Ironium, Boranium, Germanium ] |> List.filter (Orders.cargoName >> (==) name) |> List.map mineralText |> String.concat
    in
    dl [ class "grid grid-cols-[auto_1fr] gap-x-2" ]
        (List.concatMap (\( name, amount ) -> [ dt [ class (color name) ] [ text name ], dd [ class "text-right" ] [ around name (text (number amount ++ "kT")) ] ]) list)


{-| Those of the original: green for what is complete next year, blue for what is started, gray for what the planet does
not need, and red for what will never be built.
-}
scheduleColor : Production -> String
scheduleColor { auto, first, last } =
    if first <= 0 && last <= 0 then
        "opacity-50"

    else if first == 1 && last == 1 then
        "text-green-400"

    else if first == 1 then
        "text-blue-400"

    else if first == 100 && not auto then
        "text-red-400"

    else
        ""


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
        ( Just cargo, Just { cargoCapacity } ) ->
            let
                bars =
                    [ { color = mineralColor Ironium, amount = cargo.minerals.ironium }
                    , { color = mineralColor Boranium, amount = cargo.minerals.boranium }
                    , { color = mineralColor Germanium, amount = cargo.minerals.germanium }
                    , { color = mineralColor Colonists, amount = cargo.colonists // 100 }
                    ]
            in
            gauge "Cargo" bars cargoCapacity (number (List.sum (List.map .amount bars)) ++ " of " ++ number cargoCapacity ++ "kT")

        _ ->
            text ""


mineralText : CargoKind -> String
mineralText kind =
    case kind of
        Ironium ->
            "text-blue-400"

        Boranium ->
            "text-green-400"

        Germanium ->
            "text-yellow-300"

        _ ->
            ""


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
