module Summary exposing (view)

{-| What the player knows about the selected object.
-}

import Html exposing (Html, button, dd, div, dl, dt, h2, h3, li, text, ul)
import Html.Attributes exposing (class)
import Html.Events exposing (onClick)
import Map.Object as Object exposing (Object)
import Turn exposing (Cargo, Fleet, Minerals, Planet, PlanetId(..), Point, Turn)


view : (Object -> msg) -> Turn -> Object -> Html msg
view select turn object =
    let
        place =
            Object.position object
    in
    div [ class "flex flex-col gap-4" ]
        [ div []
            [ h2 [ class "text-lg font-bold" ] [ text (Object.name turn object) ]
            , div [ class "text-sm opacity-70" ] [ text (subtitle object ++ "X: " ++ String.fromInt place.x ++ " Y: " ++ String.fromInt place.y) ]
            ]
        , details turn object
        , others select turn object
        ]


subtitle : Object -> String
subtitle object =
    case object of
        Object.Planet planet ->
            let
                (PlanetId id) =
                    planet.id
            in
            "ID #" ++ String.fromInt (id + 1) ++ " · "

        _ ->
            ""


details : Turn -> Object -> Html msg
details turn object =
    case object of
        Object.Planet planet ->
            planetDetails turn planet

        Object.Fleet fleet ->
            fleetDetails turn fleet

        Object.Wormhole { destination } ->
            rows [ ( "Destination", destination |> Maybe.map point |> Maybe.withDefault "Unknown" ) ]

        Object.Trader { warp } ->
            rows [ ( "Warp", String.fromInt warp ) ]

        Object.Packet { owner } ->
            rows [ ( "Owner", Turn.playerName turn owner ) ]

        Object.Salvage { minerals } ->
            rows (mineralRows "kT" minerals)

        Object.Minefield { owner, radius } ->
            rows
                [ ( "Owner", Turn.playerName turn owner )
                , ( "Radius", String.fromInt radius ++ " light-years" )
                ]


planetDetails : Turn -> Planet -> Html msg
planetDetails turn planet =
    case planet.value of
        Nothing ->
            div [ class "opacity-70" ] [ text "This planet has not been explored." ]

        Just value ->
            div [ class "flex flex-col gap-4" ]
                [ rows
                    (List.filterMap identity
                        [ Maybe.map (\owner -> ( "Owner", Turn.playerName turn owner )) planet.owner
                        , Just ( "Value", String.fromInt value ++ "%" )
                        , Maybe.map (\_ -> ( "Population", population turn planet )) planet.owner
                        , flag planet.homeworld ( "Homeworld", "yes" )
                        , flag planet.starbase ( "Starbase", "yes" )
                        , Maybe.map (\{ mines } -> ( "Mines", number mines )) planet.installations
                        , Maybe.map (\{ factories } -> ( "Factories", number factories )) planet.installations
                        , Maybe.map (\{ defenses } -> ( "Defenses", number defenses )) planet.installations
                        ]
                    )
                , section "Minerals on the surface"
                    (planet.surface |> Maybe.map (mineralRows "kT" >> rows) |> Maybe.withDefault (text "Unknown"))
                , section "Mineral concentrations"
                    (planet.concentration |> Maybe.map (mineralRows "" >> rows) |> Maybe.withDefault (text "Unknown"))
                ]


population : Turn -> Planet -> String
population turn planet =
    if planet.owner == Just turn.player then
        number planet.population

    else
        "about " ++ number planet.population


flag : Bool -> a -> Maybe a
flag condition value =
    if condition then
        Just value

    else
        Nothing


fleetDetails : Turn -> Fleet -> Html msg
fleetDetails turn fleet =
    div [ class "flex flex-col gap-4" ]
        [ rows
            (( "Owner", Turn.playerName turn fleet.owner )
                :: ( "Ships", number fleet.ships )
                :: (case fleet.seen of
                        Just { mass, warp } ->
                            [ ( "Mass", number mass ++ " kT" ), ( "Warp", String.fromInt warp ) ]

                        Nothing ->
                            []
                   )
            )
        , section "Cargo" (fleet.cargo |> Maybe.map (cargoRows >> rows) |> Maybe.withDefault (text "Unknown"))
        , if List.isEmpty fleet.route then
            text ""

          else
            section "Route"
                (ul [] (List.map (\waypoint -> li [] [ text (placeName turn waypoint.position ++ ", warp " ++ String.fromInt waypoint.warp) ]) fleet.route))
        ]


cargoRows : Cargo -> List ( String, String )
cargoRows cargo =
    mineralRows "kT" cargo.minerals
        ++ [ ( "Colonists", number cargo.colonists ), ( "Fuel", number cargo.fuel ++ " mg" ) ]


placeName : Turn -> Point -> String
placeName turn place =
    turn.planets
        |> List.filter (\planet -> planet.position == place)
        |> List.head
        |> Maybe.map .name
        |> Maybe.withDefault (point place)


point : Point -> String
point { x, y } =
    "(" ++ String.fromInt x ++ ", " ++ String.fromInt y ++ ")"


{-| The rest of what is at the same place.
-}
others : (Object -> msg) -> Turn -> Object -> Html msg
others select turn object =
    case Object.at (Object.position object) turn |> List.filter ((/=) object) of
        [] ->
            text ""

        list ->
            section "Also here"
                (ul [ class "flex flex-col items-start" ]
                    (List.map (\other -> li [] [ button [ class "link link-hover text-left", onClick (select other) ] [ text (Object.name turn other) ] ]) list)
                )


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


mineralRows : String -> Minerals -> List ( String, String )
mineralRows unit { ironium, boranium, germanium } =
    let
        amount value =
            String.trim (number value ++ " " ++ unit)
    in
    [ ( "Ironium", amount ironium ), ( "Boranium", amount boranium ), ( "Germanium", amount germanium ) ]


{-| With commas between the thousands, as in the game.
-}
number : Int -> String
number value =
    if value < 0 then
        "-" ++ number (negate value)

    else if value < 1000 then
        String.fromInt value

    else
        number (value // 1000) ++ "," ++ String.padLeft 3 '0' (String.fromInt (modBy 1000 value))
