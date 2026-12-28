module Summary exposing (view)

{-| What the player knows about the selected object.
-}

import Format exposing (number)
import Html exposing (Html, button, div, h2, li, p, span, text, ul)
import Html.Attributes exposing (class, style, title)
import Html.Events exposing (onClick)
import Map.Object as Object exposing (Object)
import Orders
import Pane
import Picture
import Population
import Turn exposing (Cargo, Environment, Fleet, Minerals, Orders, Planet, PlanetId(..), Point, Race, Range, Terraformed, Turn)


{-| `scale` is the amount of minerals that fills a bar, in kT.
-}
view : (Object -> msg) -> Int -> Turn -> Object -> Html msg
view select scale turn object =
    let
        place =
            Object.position object

        { facts, graphs } =
            details scale turn object
    in
    div [ class "@container text-sm" ]
        [ div [ class "grid grid-cols-1 @min-[38rem]:grid-cols-2 gap-x-6 gap-y-2 items-start" ]
            [ div [ class "grid grid-cols-1 @min-[24rem]:grid-cols-2 gap-x-4 gap-y-2 min-w-0 items-start" ]
                (div [ class "flex gap-3 items-center" ]
                    [ picture turn object
                    , div [ class "min-w-0" ]
                        [ h2 [ class "text-base font-bold" ] [ text (Object.name turn object ++ homeworld object) ]
                        , div [ class "opacity-70" ] [ text (subtitle object ++ "X: " ++ String.fromInt place.x ++ " Y: " ++ String.fromInt place.y) ]
                        , age turn object
                        ]
                    ]
                    :: facts
                )
            , div [ class "flex flex-col gap-2 min-w-0 empty:hidden" ] graphs
            , others select turn object
            ]
        ]


picture : Turn -> Object -> Html msg
picture turn object =
    case object of
        Object.Fleet fleet ->
            Picture.fleet turn fleet |> Maybe.map (Picture.withPluses (List.length fleet.composition - 1)) |> Maybe.withDefault (text "")

        Object.Planet { id } ->
            Picture.planet id |> Maybe.map (Picture.view "size-16 shrink-0") |> Maybe.withDefault (text "")

        _ ->
            text ""


subtitle : Object -> String
subtitle object =
    case object of
        Object.Planet planet ->
            let
                (PlanetId id) =
                    planet.id
            in
            "ID: " ++ String.fromInt (id + 1) ++ " "

        _ ->
            ""


homeworld : Object -> String
homeworld object =
    case object of
        Object.Planet planet ->
            if planet.homeworld then
                " (HW)"

            else
                ""

        _ ->
            ""


{-| Beside each other when there is the place.
-}
type alias Details msg =
    { facts : List (Html msg), graphs : List (Html msg) }


facts_ : List ( String, String ) -> Details msg
facts_ rows =
    { facts = [ Pane.rows rows ], graphs = [] }


details : Int -> Turn -> Object -> Details msg
details scale turn object =
    case object of
        Object.Planet planet ->
            planetDetails scale turn planet

        Object.Fleet fleet ->
            fleetDetails turn fleet

        Object.Wormhole { destination } ->
            facts_ [ ( "Destination", destination |> Maybe.map point |> Maybe.withDefault "Unknown" ) ]

        Object.Trader { warp } ->
            facts_ [ ( "Traveling at Warp", String.fromInt warp ) ]

        Object.Packet { owner, warp, destination, minerals } ->
            facts_
                ([ ( "Owner", Turn.playerName turn owner )
                 , ( "Traveling at Warp", String.fromInt warp )
                 , ( "Destination", Turn.planetWith destination turn |> Maybe.map .name |> Maybe.withDefault "Unknown" )
                 ]
                    ++ mineralRows "kT" minerals
                )

        Object.Salvage { owner, minerals } ->
            facts_ (( "Owner", Turn.playerName turn owner ) :: mineralRows "kT" minerals)

        Object.Minefield { owner, radius } ->
            facts_
                [ ( "Owner", Turn.playerName turn owner )
                , ( "Field Radius", String.fromInt radius ++ " l.y." )
                ]


planetDetails : Int -> Turn -> Planet -> Details msg
planetDetails scale turn planet =
    case planet.reported of
        Nothing ->
            { facts = [ div [ class "opacity-70" ] [ text "???" ] ], graphs = [] }

        Just _ ->
            { facts =
                [ div []
                    [ Pane.rows
                        (List.filterMap identity
                            [ Maybe.map (\owner -> ( "Owner", Turn.playerName turn owner )) planet.owner
                            , Maybe.map (\value -> ( "Value", Format.value value planet.terraformed )) planet.value
                            , flag planet.starbase ( "Starbase", planet.starbaseDesign )
                            ]
                        )
                    , population turn planet
                    ]
                ]
            , graphs =
                [ planet.environment |> Maybe.map (environmentBars turn.race planet.terraformed) |> Maybe.withDefault (text "")
                , if planet.value == Nothing then
                    text ""

                  else
                    mineralBars scale planet
                ]
            }


age : Turn -> Object -> Html msg
age turn object =
    case object of
        Object.Planet { reported } ->
            reported |> Maybe.map (\year -> report (turn.year - year)) |> Maybe.withDefault (text "")

        _ ->
            text ""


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
                (tolerance name format range)
                [ range |> Maybe.map (\{ low, high } -> part "inset-y-0" color (toFloat low) (toFloat (high - low))) |> Maybe.withDefault (text "")
                , part "top-1/2 -translate-y-1/2 h-0.5" "bg-white" (toFloat (min value best)) (toFloat (abs (best - value)))
                , mark (toFloat value)
                ]
                [ format value ]
    in
    graph
        [ factor "Gravity" "bg-blue-700" Format.gravity race.gravity .gravity
        , factor "Temperature" "bg-red-800" Format.temperature race.temperature .temperature
        , factor "Radiation" "bg-green-700" Format.radiation race.radiation .radiation
        ]


tolerance : String -> (Int -> String) -> Maybe Range -> String
tolerance name format range =
    case range of
        Just { low, high } ->
            "Your colonists prefer planets where the " ++ name ++ " is between " ++ format low ++ " and " ++ format high ++ "."

        Nothing ->
            "Your colonists are immune to the effects of " ++ name ++ "."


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
                ("On Surface: "
                    ++ (surface |> Maybe.map (\amount -> number amount ++ "kT") |> Maybe.withDefault "???")
                    ++ "\nMineral Concentration: "
                    ++ (concentration |> Maybe.map String.fromInt |> Maybe.withDefault "???")
                    ++ (if planet.mined == Nothing then
                            ""

                        else
                            "\nMining Rate: " ++ number mined ++ "kT"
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
    graph
        [ mineral "Ironium" "bg-blue-600" .ironium
        , mineral "Boranium" "bg-green-600" .boranium
        , mineral "Germanium" "bg-yellow-400" .germanium
        ]


graph : List (Html msg) -> Html msg
graph =
    div [ class "flex flex-col gap-1" ]


graphRow : String -> String -> List (Html msg) -> List String -> Html msg
graphRow name description parts values =
    div [ class "flex items-center gap-2", title description ]
        [ span [ class "opacity-70 w-20 shrink-0" ] [ text name ]
        , div [ class "relative grow h-2.5 bg-black" ] parts
        , div [ class "flex gap-2 w-36 shrink-0" ] (List.map2 (\width value -> span [ class ("text-right " ++ width) ] [ text value ]) [ "w-18", "w-9", "w-5" ] values)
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


{-| A click opens what the original tells in a popup.
-}
population : Turn -> Planet -> Html msg
population turn planet =
    let
        amount =
            if planet.owner == Nothing then
                "Uninhabited"

            else if planet.owner == Just turn.player then
                number planet.population

            else
                "±" ++ number planet.population
    in
    case Population.describe turn planet of
        [] ->
            text ""

        sentences ->
            Html.details []
                [ Html.summary [ class "flex justify-between cursor-pointer" ]
                    [ span [ class "opacity-70" ] [ text "Population" ], span [ class "underline decoration-dotted underline-offset-4" ] [ text amount ] ]
                , div [ class "bg-base-100 rounded-box p-2 my-1 text-sm flex flex-col gap-1" ] (List.map (\sentence -> Html.p [] [ text sentence ]) sentences)
                ]


flag : Bool -> a -> Maybe a
flag condition value =
    if condition then
        Just value

    else
        Nothing


fleetDetails : Turn -> Fleet -> Details msg
fleetDetails turn fleet =
    case fleet.orders of
        Just orders ->
            ownFleet fleet orders

        Nothing ->
            { facts =
                [ Pane.rows
                    (( "Owner", Turn.playerName turn fleet.owner )
                        :: ( "Ship Count", number fleet.ships )
                        :: (fleet.seen |> Maybe.map (\{ mass, warp } -> [ ( "Fleet Mass", number mass ++ " kT" ), ( "Warp Speed", warpSpeed warp ) ]) |> Maybe.withDefault [])
                    )
                , Pane.section "Fleet Composition" (ul [] (List.map (\{ name, ships } -> li [] [ text (name ++ " " ++ number ships) ]) fleet.composition))
                ]
            , graphs = [ Pane.section "Fuel & Cargo" (fleet.cargo |> Maybe.map (.minerals >> mineralRows "kT" >> Pane.rows) |> Maybe.withDefault (text "Unknown")) ]
            }


{-| The command pane has the rest.
-}
ownFleet : Fleet -> Orders -> Details msg
ownFleet fleet orders =
    let
        next =
            List.head fleet.route

        mines verb amount =
            if amount == 0 then
                text ""

            else
                p [] [ text ("This fleet can " ++ verb ++ " " ++ number amount ++ " mines per year.") ]
    in
    { facts =
        [ Pane.rows
            [ ( "Ship Count", number fleet.ships )
            , ( "Fleet Mass", number orders.mass ++ "kT" )
            , ( "Next Waypoint", next |> Maybe.map Format.waypoint |> Maybe.withDefault "(none)" )
            , ( "Waypoint Task", next |> Maybe.map .task |> Maybe.withDefault orders.here |> Maybe.map Orders.describe |> Maybe.withDefault "(no task here)" )
            , ( "Warp Speed"
              , next
                    |> Maybe.map
                        (\waypoint ->
                            if waypoint.stargate then
                                "Use Stargate"

                            else
                                warpSpeed waypoint.warp
                        )
                    |> Maybe.withDefault "(stopped)"
              )
            ]
        ]
    , graphs =
        [ div [ class "flex flex-col gap-1" ] [ Pane.fuelGauge fleet, Pane.cargoGauge fleet ]
        , mines "destroy up to" orders.sweeps
        , mines "lay" orders.mines
        ]
    }


warpSpeed : Int -> String
warpSpeed warp =
    if warp == 0 then
        "(stopped)"

    else
        String.fromInt warp


point : Point -> String
point { x, y } =
    "(" ++ String.fromInt x ++ ", " ++ String.fromInt y ++ ")"


{-| The rest of what is at the same place.
-}
others : (Object -> msg) -> Turn -> Object -> Html msg
others select turn object =
    let
        list =
            Object.at (Object.position object) turn |> List.filter ((/=) object)

        ( planets, rest ) =
            List.partition Object.isPlanet list

        ( fleets, things ) =
            List.partition Object.isFleet rest

        links =
            List.map (\other -> li [] [ button [ class "link link-hover text-left", onClick (select other) ] [ text (Object.name turn other) ] ])
                >> ul [ class "flex flex-col items-start" ]

        titled title objects =
            if List.isEmpty objects then
                text ""

            else
                Pane.section title (links objects)
    in
    div [ class "flex flex-col gap-4 empty:hidden" ]
        [ titled "Orbiting" planets
        , titled
            (if Object.isPlanet object then
                "Fleets in Orbit"

             else
                "Other Fleets Here"
            )
            fleets
        , if List.isEmpty things then
            text ""

          else
            links things
        ]


mineralRows : String -> Minerals -> List ( String, String )
mineralRows unit { ironium, boranium, germanium } =
    let
        amount value =
            String.trim (number value ++ " " ++ unit)
    in
    [ ( "Ironium", amount ironium ), ( "Boranium", amount boranium ), ( "Germanium", amount germanium ) ]
