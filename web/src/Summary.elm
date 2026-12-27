module Summary exposing (view)

{-| What the player knows about the selected object.
-}

import Format exposing (number)
import Html exposing (Html, button, dd, div, dl, dt, h2, h3, li, span, text, ul)
import Html.Attributes exposing (class, style, title)
import Html.Events exposing (onClick)
import Map.Object as Object exposing (Object)
import Turn exposing (Cargo, Economy, Environment, Fleet, Installations, Minerals, Planet, PlanetId(..), Point, Race, Range, Terraformed, Turn)


{-| `scale` is the amount of minerals that fills a bar, in kT.
-}
view : (Object -> msg) -> Int -> Turn -> Object -> Html msg
view select scale turn object =
    let
        place =
            Object.position object
    in
    div [ class "flex flex-col gap-4" ]
        [ div []
            [ h2 [ class "text-lg font-bold" ] [ text (Object.name turn object) ]
            , div [ class "text-sm opacity-70" ] [ text (subtitle object ++ "X: " ++ String.fromInt place.x ++ " Y: " ++ String.fromInt place.y) ]
            ]
        , details scale turn object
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


details : Int -> Turn -> Object -> Html msg
details scale turn object =
    case object of
        Object.Planet planet ->
            planetDetails scale turn planet

        Object.Fleet fleet ->
            fleetDetails turn fleet

        Object.Wormhole { destination } ->
            rows [ ( "Destination", destination |> Maybe.map point |> Maybe.withDefault "Unknown" ) ]

        Object.Trader { warp } ->
            rows [ ( "Warp", String.fromInt warp ) ]

        Object.Packet { owner, warp, destination, minerals } ->
            rows
                ([ ( "Owner", Turn.playerName turn owner )
                 , ( "Warp", String.fromInt warp )
                 , ( "Destination", Turn.planetWith destination turn |> Maybe.map .name |> Maybe.withDefault "Unknown" )
                 ]
                    ++ mineralRows "kT" minerals
                )

        Object.Salvage { owner, minerals } ->
            rows (( "Owner", Turn.playerName turn owner ) :: mineralRows "kT" minerals)

        Object.Minefield { owner, radius } ->
            rows
                [ ( "Owner", Turn.playerName turn owner )
                , ( "Radius", String.fromInt radius ++ " light-years" )
                ]


planetDetails : Int -> Turn -> Planet -> Html msg
planetDetails scale turn planet =
    case planet.reported of
        Nothing ->
            div [ class "opacity-70" ] [ text "This planet has not been explored." ]

        Just year ->
            div [ class "flex flex-col gap-4" ]
                [ report (turn.year - year)
                , rows
                    (List.filterMap identity
                        [ Maybe.map (\owner -> ( "Owner", Turn.playerName turn owner )) planet.owner
                        , Maybe.map (\value -> ( "Value", worth value planet.terraformed )) planet.value
                        , Maybe.map (\_ -> ( "Population", population turn planet )) (Maybe.andThen (\_ -> planet.owner) planet.value)
                        , flag planet.homeworld ( "Homeworld", "yes" )
                        , flag planet.starbase ( "Starbase", planet.economy |> Maybe.map .starbaseDesign |> Maybe.withDefault "yes" )
                        ]
                        ++ (Maybe.map2 (economyRows turn planet) planet.installations planet.economy |> Maybe.withDefault [])
                    )
                , planet.environment |> Maybe.map (environmentBars turn.race planet.terraformed) |> Maybe.withDefault (text "")
                , if planet.value == Nothing then
                    text ""

                  else
                    mineralBars scale planet
                , planet.economy |> Maybe.map viewQueue |> Maybe.withDefault (text "")
                ]


economyRows : Turn -> Planet -> Installations -> Economy -> List ( String, String )
economyRows turn planet { mines, factories, defenses } economy =
    let
        of_ present most =
            number present ++ " of " ++ number most

        name id =
            Turn.planetWith id turn |> Maybe.map .name |> Maybe.withDefault "Unknown"
    in
    [ ( "Capacity", String.fromInt (Turn.capacity planet economy) ++ "%" )
    , ( "Resources", number economy.resources )
    , ( "Mines", of_ mines economy.maxMines )
    , ( "Factories", of_ factories economy.maxFactories )
    , ( "Defenses", of_ defenses economy.maxDefenses )
    , ( "Defense coverage", Format.coverage economy.coverage )
    ]
        ++ List.filterMap identity
            [ economy.packets |> Maybe.map (\packets -> ( "Packets to", name packets.planet ++ ", warp " ++ String.fromInt packets.warp ))
            , economy.route |> Maybe.map (\route -> ( "New fleets to", name route ))
            , flag economy.researchGetsLeftovers ( "Research", "only leftovers" )
            ]


viewQueue : Economy -> Html msg
viewQueue { queue } =
    section "Production"
        (if List.isEmpty queue then
            text "The queue is empty"

         else
            ul [] (List.map (\item -> li [] [ text (Format.production item) ]) queue)
        )


{-| Red after five years, as in the original.
-}
report : Int -> Html msg
report years =
    div
        [ class
            (if years > 5 then
                "text-red-400"

             else
                "opacity-70"
            )
        ]
        [ text ("Report is " ++ Format.age years) ]


{-| With the value after terraforming between parentheses, when it is better.
-}
worth : Int -> Maybe Terraformed -> String
worth value terraformed =
    String.fromInt value
        ++ "%"
        ++ (case terraformed of
                Just best ->
                    if best.value > value then
                        " (" ++ String.fromInt best.value ++ "%)"

                    else
                        ""

                Nothing ->
                    ""
           )


{-| The colored part is where the race can live, the mark is the planet, and the line is how far the player can
terraform it.
-}
environmentBars : Race -> Maybe Terraformed -> Environment -> Html msg
environmentBars race terraformed environment =
    let
        factor name color format range get =
            let
                value =
                    get environment

                best =
                    terraformed |> Maybe.map (.environment >> get) |> Maybe.withDefault value
            in
            graphRow name
                (tolerance format range)
                [ range |> Maybe.map (\{ low, high } -> part "inset-y-0" color (toFloat low) (toFloat (high - low))) |> Maybe.withDefault (text "")
                , part "top-1/2 -translate-y-1/2 h-0.5" "bg-white" (toFloat (min value best)) (toFloat (abs (best - value)))
                , mark (toFloat value)
                ]
                [ format value ]
    in
    section "Environment"
        (graph
            [ factor "Gravity" "bg-blue-700" Format.gravity race.gravity .gravity
            , factor "Temperature" "bg-red-800" Format.temperature race.temperature .temperature
            , factor "Radiation" "bg-green-700" Format.radiation race.radiation .radiation
            ]
        )


tolerance : (Int -> String) -> Maybe Range -> String
tolerance format range =
    case range of
        Just { low, high } ->
            "Your race can live from " ++ format low ++ " to " ++ format high

        Nothing ->
            "Your race is immune"


{-| The bar is what is on the surface, then in a darker color what will be mined until next year. The mark is the
concentration. All as in the original.
-}
mineralBars : Int -> Planet -> Html msg
mineralBars scale planet =
    let
        mineral name color get =
            let
                concentration =
                    Maybe.map get planet.concentration

                surface =
                    Maybe.map get planet.surface

                mined =
                    planet.mined |> Maybe.map get |> Maybe.withDefault 0

                width amount =
                    min 100 (toFloat amount * 100 / toFloat scale)

                present =
                    Maybe.withDefault 0 surface
            in
            graphRow name
                ("Concentration: "
                    ++ (concentration |> Maybe.map String.fromInt |> Maybe.withDefault "unknown")
                    ++ (if planet.mined == Nothing then
                            ""

                        else
                            ". Mined until next year: " ++ number mined ++ " kT"
                       )
                )
                [ part "inset-y-0" (color ++ " opacity-50") 0 (width (present + mined))
                , part "inset-y-0" color 0 (width present)
                , concentration |> Maybe.map (toFloat >> min 100 >> mark) |> Maybe.withDefault (text "")
                ]
                [ surface |> Maybe.map (\amount -> number amount ++ " kT") |> Maybe.withDefault "? kT"
                , if planet.mined == Nothing then
                    ""

                  else
                    "+" ++ number mined
                , concentration |> Maybe.map String.fromInt |> Maybe.withDefault "?"
                ]
    in
    section "Minerals and concentrations"
        (graph
            [ mineral "Ironium" "bg-blue-600" .ironium
            , mineral "Boranium" "bg-green-600" .boranium
            , mineral "Germanium" "bg-yellow-400" .germanium
            ]
        )


graph : List (Html msg) -> Html msg
graph =
    div [ class "flex flex-col gap-1" ]


graphRow : String -> String -> List (Html msg) -> List String -> Html msg
graphRow name description parts values =
    div [ title description ]
        [ div [ class "flex gap-2" ]
            (span [ class "opacity-70 grow" ] [ text name ]
                :: List.map (\value -> span [ class "text-right min-w-8" ] [ text value ]) values
            )
        , div [ class "relative h-2 bg-black" ] parts
        ]


{-| From the left and of this width, in percent.
-}
part : String -> String -> Float -> Float -> Html msg
part place color left width =
    div [ class "absolute", class place, class color, style "left" (percent left), style "width" (percent width) ] []


mark : Float -> Html msg
mark left =
    div [ class "absolute top-0 size-2 -translate-x-1/2 rotate-45 bg-white outline outline-black", style "left" (percent left) ] []


percent : Float -> String
percent value =
    String.fromFloat value ++ "%"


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
