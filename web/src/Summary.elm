module Summary exposing (view)

{-| What the player knows about the selected object.
-}

import Explain exposing (Subject(..))
import Format exposing (number)
import Html exposing (Html, button, div, h2, input, label, li, p, span, text, ul)
import Html.Attributes exposing (checked, class, disabled, style, type_)
import Html.Events exposing (onCheck, onClick)
import Map.Object as Object exposing (Object)
import Orders
import Pane
import Picture
import Turn exposing (CargoKind(..), Environment, Fleet, Minefield, Minerals, Orders, Planet, PlanetId(..), Point, Race, Range, Terraformed, Turn)


{-| `detonate` is Nothing when the player cannot give orders.
-}
type alias Config msg =
    { select : Object -> msg
    , explain : Explain.Shown -> msg
    , detonate : Maybe ({ minefield : Int, detonating : Bool } -> msg)
    }


{-| `scale` is the amount of minerals that fills a bar, in kT.
-}
view : Config msg -> Int -> Turn -> Object -> Html msg
view ({ select, explain } as config) scale turn object =
    let
        place =
            Object.position object

        { facts, graphs } =
            details config scale turn object
    in
    div [ class "@container text-sm" ]
        [ div [ class "grid grid-cols-1 @min-[38rem]:grid-cols-2 gap-x-6 gap-y-2 items-start" ]
            [ div [ class "grid grid-cols-1 @min-[24rem]:grid-cols-2 gap-x-4 gap-y-2 min-w-0 items-start" ]
                (div [ class "flex gap-3 items-center" ]
                    [ picture explain turn object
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


picture : (Explain.Shown -> msg) -> Turn -> Object -> Html msg
picture explain turn object =
    case object of
        Object.Fleet fleet ->
            Picture.fleet turn fleet
                |> Maybe.map (\drawing -> Explain.link explain (shipsOf fleet) [ Picture.withPluses (List.length fleet.composition - 1) drawing ])
                |> Maybe.withDefault (text "")

        Object.Planet { id } ->
            Picture.planet id |> Maybe.map (Picture.view "size-16 shrink-0") |> Maybe.withDefault (text "")

        _ ->
            text ""


shipsOf : Fleet -> Subject
shipsOf { owner, number } =
    Ships { owner = owner, number = number }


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


facts_ : List ( Html msg, Html msg ) -> Details msg
facts_ rows =
    { facts = [ Pane.rowsOf rows ], graphs = [] }


plain : ( String, String ) -> ( Html msg, Html msg )
plain =
    Tuple.mapBoth text text


ownerRow : (Explain.Shown -> msg) -> Turn -> Int -> ( Html msg, Html msg )
ownerRow explain turn owner =
    Explain.row explain (Player owner) ( "Owner", Turn.playerName turn owner )


details : Config msg -> Int -> Turn -> Object -> Details msg
details { explain, detonate } scale turn object =
    case object of
        Object.Planet planet ->
            planetDetails explain scale turn planet

        Object.Fleet fleet ->
            fleetDetails explain turn fleet

        Object.Wormhole { destination } ->
            facts_ [ plain ( "Destination", destination |> Maybe.map point |> Maybe.withDefault "Unknown" ) ]

        Object.Trader { warp } ->
            facts_ [ plain ( "Traveling at Warp", String.fromInt warp ) ]

        Object.Packet { owner, warp, destination, minerals } ->
            facts_
                ([ ownerRow explain turn owner
                 , plain ( "Traveling at Warp", String.fromInt warp )
                 , plain ( "Destination", Turn.planetWith destination turn |> Maybe.map .name |> Maybe.withDefault "Unknown" )
                 ]
                    ++ List.map plain (mineralRows "kT" minerals)
                )

        Object.Salvage { owner, minerals } ->
            facts_ (ownerRow explain turn owner :: List.map plain (mineralRows "kT" minerals))

        Object.Minefield field ->
            minefieldDetails explain detonate turn field


{-| Only the Space Demolition race detonates its fields.
-}
minefieldDetails : (Explain.Shown -> msg) -> Maybe ({ minefield : Int, detonating : Bool } -> msg) -> Turn -> Minefield -> Details msg
minefieldDetails explain detonate turn field =
    let
        own =
            List.filter (.owner >> (==) field.owner) turn.minefields

        rank =
            own |> List.filter (\one -> one.number <= field.number) |> List.length
    in
    { facts =
        [ Pane.rowsOf
            ([ ownerRow explain turn field.owner
             , Explain.row explain (Technology field.technology) ( "Field Type", field.kind )
             , plain ( "Field Radius", String.fromInt field.radius ++ " l.y. (" ++ number field.mines ++ " mines)" )
             , plain ( "Decay rate", number field.decay ++ " / year" )
             ]
                ++ (if field.owner == turn.player then
                        [ plain ( "Field", String.fromInt rank ++ " of " ++ String.fromInt (List.length own) ) ]

                    else
                        []
                   )
            )
        , if field.canDetonate then
            label [ class "flex items-center gap-2 cursor-pointer" ]
                [ input
                    (type_ "checkbox"
                        :: class "checkbox checkbox-xs pointer-coarse:checkbox-md"
                        :: checked field.detonating
                        :: (case detonate of
                                Just change ->
                                    [ onCheck (\detonating -> change { minefield = field.number, detonating = detonating }) ]

                                Nothing ->
                                    [ disabled True ]
                           )
                    )
                    []
                , text "Detonate Mine Field Next Year"
                ]

          else
            text ""
        ]
    , graphs = []
    }


planetDetails : (Explain.Shown -> msg) -> Int -> Turn -> Planet -> Details msg
planetDetails explain scale turn planet =
    case planet.reported of
        Nothing ->
            { facts = [ div [ class "opacity-70" ] [ text "???" ] ], graphs = [] }

        Just _ ->
            { facts =
                [ Pane.rowsOf
                    (List.filterMap identity
                        [ Maybe.map (ownerRow explain turn) planet.owner
                        , Maybe.map (\value -> Explain.row explain (People planet.id) ( "Value", Format.value value planet.terraformed )) planet.value
                        , flag planet.starbase (starbaseRow explain planet)
                        , Maybe.map (\_ -> Explain.row explain (People planet.id) ( "Population", population turn planet )) planet.value
                        ]
                    )
                ]
            , graphs =
                [ planet.environment |> Maybe.map (environmentBars explain turn.race planet) |> Maybe.withDefault (text "")
                , if planet.value == Nothing then
                    text ""

                  else
                    mineralBars explain scale planet
                ]
            }


starbaseRow : (Explain.Shown -> msg) -> Planet -> ( Html msg, Html msg )
starbaseRow explain planet =
    let
        row =
            ( "Starbase", planet.starbaseDesign )
    in
    Maybe.map2 (\owner id -> Explain.row explain (Starbase { owner = owner, id = id }) row) planet.owner planet.starbaseId |> Maybe.withDefault (plain row)


population : Turn -> Planet -> String
population turn planet =
    if planet.owner == Nothing then
        "Uninhabited"

    else if planet.owner == Just turn.player then
        number planet.population

    else
        "±" ++ number planet.population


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
environmentBars : (Explain.Shown -> msg) -> Race -> Planet -> Environment -> Html msg
environmentBars explain race { id, terraformed } environment =
    let
        factor subject name color format range get =
            let
                value =
                    get environment

                best =
                    terraformed |> Maybe.map (.environment >> get) |> Maybe.withDefault value
            in
            graphRow explain
                (Conditions id subject)
                name
                [ range |> Maybe.map (\{ low, high } -> part "inset-y-0" color (toFloat low) (toFloat (high - low))) |> Maybe.withDefault (text "")
                , part "top-1/2 -translate-y-1/2 h-0.5" "bg-white" (toFloat (min value best)) (toFloat (abs (best - value)))
                , mark (toFloat value)
                ]
                [ format value ]
    in
    graph
        [ factor Explain.Gravity "Gravity" "bg-blue-700" Format.gravity race.gravity .gravity
        , factor Explain.Temperature "Temperature" "bg-red-800" Format.temperature race.temperature .temperature
        , factor Explain.Radiation "Radiation" "bg-green-700" Format.radiation race.radiation .radiation
        ]


{-| The bar is what is on the surface, then in a darker color what will be mined until next year. The mark is the
concentration. All as in the original.
-}
mineralBars : (Explain.Shown -> msg) -> Int -> Planet -> Html msg
mineralBars explain scale planet =
    let
        mineral kind color get =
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
            graphRow explain
                (Mineral planet.id kind)
                (Orders.cargoName kind)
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
        [ mineral Ironium "bg-blue-600" .ironium
        , mineral Boranium "bg-green-600" .boranium
        , mineral Germanium "bg-yellow-400" .germanium
        ]


graph : List (Html msg) -> Html msg
graph =
    div [ class "flex flex-col gap-1" ]


graphRow : (Explain.Shown -> msg) -> Subject -> String -> List (Html msg) -> List String -> Html msg
graphRow explain subject name parts values =
    Explain.area explain
        subject
        [ class "flex items-center gap-2 cursor-pointer" ]
        [ span [ class "opacity-70 w-20 shrink-0" ] [ text name ]
        , span [ class "relative grow h-2.5 bg-black" ] parts
        , span [ class "flex gap-2 w-36 shrink-0" ] (List.map2 (\width value -> span [ class ("text-right " ++ width) ] [ text value ]) [ "w-18", "w-9", "w-5" ] values)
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


flag : Bool -> a -> Maybe a
flag condition value =
    if condition then
        Just value

    else
        Nothing


fleetDetails : (Explain.Shown -> msg) -> Turn -> Fleet -> Details msg
fleetDetails explain turn fleet =
    case fleet.orders of
        Just orders ->
            ownFleet explain fleet orders

        Nothing ->
            { facts =
                [ Pane.rowsOf
                    (ownerRow explain turn fleet.owner
                        :: Explain.row explain (shipsOf fleet) ( "Ship Count", number fleet.ships )
                        :: (fleet.seen |> Maybe.map (\{ mass, warp } -> [ plain ( "Fleet Mass", number mass ++ " kT" ), plain ( "Warp Speed", warpSpeed warp ) ]) |> Maybe.withDefault [])
                    )
                , Pane.section "Fleet Composition" (ul [] (List.map (\{ design, name, ships } -> li [] [ Explain.link explain (Ship { owner = fleet.owner, id = design }) [ text (name ++ " " ++ number ships) ] ]) fleet.composition))
                ]
            , graphs = [ Pane.section "Fuel & Cargo" (fleet.cargo |> Maybe.map (.minerals >> mineralRows "kT" >> Pane.rows) |> Maybe.withDefault (text "Unknown")) ]
            }


{-| The command pane has the rest.
-}
ownFleet : (Explain.Shown -> msg) -> Fleet -> Orders -> Details msg
ownFleet explain fleet orders =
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
        [ Pane.rowsOf
            [ Explain.row explain (shipsOf fleet) ( "Ship Count", number fleet.ships )
            , plain ( "Fleet Mass", number orders.mass ++ "kT" )
            , plain ( "Next Waypoint", next |> Maybe.map Format.waypoint |> Maybe.withDefault "(none)" )
            , plain ( "Waypoint Task", next |> Maybe.map .task |> Maybe.withDefault orders.here |> Maybe.map Orders.describe |> Maybe.withDefault "(no task here)" )
            , plain
                ( "Warp Speed"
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
