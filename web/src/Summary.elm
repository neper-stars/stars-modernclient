module Summary exposing (intervals, view)

{-| What the player knows about the selected object.
-}

import Diamond
import Explain exposing (Subject(..))
import Format exposing (number)
import Html exposing (Html, button, div, h2, input, label, li, p, span, text, ul)
import Html.Attributes exposing (attribute, checked, class, classList, disabled, style, type_)
import Html.Events exposing (onCheck, onClick)
import Icon
import Map.Object as Object exposing (Object)
import Orders
import Pane
import Picture
import Settings
import Turn exposing (CargoKind(..), Environment, Fleet, Minefield, Minerals, Orders, Planet, PlanetId(..), Point, Race, Range, Terraformed, Turn)


{-| `detonate` is Nothing when the player cannot give orders. `setScale` changes the amount of minerals that fills a bar.
-}
type alias Config msg =
    { select : Object -> msg
    , explain : Explain.Shown -> msg
    , detonate : Maybe ({ minefield : Int, detonating : Bool } -> msg)
    , setScale : Int -> msg
    , diamond : Diamond.Config msg
    }


{-| `scale` is the amount of minerals that fills a bar, in kT.
-}
view : Config msg -> Int -> Turn -> Object -> Html msg
view config scale turn object =
    case object of
        Object.Planet planet ->
            viewPlanet config scale turn planet

        _ ->
            viewOther config turn object


viewOther : Config msg -> Turn -> Object -> Html msg
viewOther ({ select, explain } as config) turn object =
    let
        place =
            Object.position object

        { facts, graphs } =
            details config turn object
    in
    div [ class "@container text-sm" ]
        [ div [ class "grid grid-cols-1 @min-[38rem]:grid-cols-2 gap-x-6 gap-y-2 items-start" ]
            [ div [ class "grid grid-cols-1 gap-x-4 gap-y-2 min-w-0 items-start", classList [ ( "@min-[24rem]:grid-cols-2", not (List.isEmpty facts) ), ( "@min-[38rem]:contents", List.isEmpty graphs ) ] ]
                (div [ class "flex gap-3 items-center" ]
                    [ picture explain turn object
                    , div [ class "min-w-0" ]
                        [ h2 [ class "text-base font-bold" ] [ text (Object.name turn object) ]
                        , div [ class "opacity-70" ] [ text ("X: " ++ String.fromInt place.x ++ " Y: " ++ String.fromInt place.y) ]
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
    let
        drawn =
            Maybe.map (Picture.view "size-16 shrink-0") >> Maybe.withDefault (text "")
    in
    case object of
        Object.Fleet fleet ->
            Picture.fleet turn fleet
                |> Maybe.map (\drawing -> Explain.link explain (shipsOf fleet) [ Picture.withPluses (List.length fleet.composition - 1) drawing ])
                |> Maybe.withDefault (text "")

        -- It has its own summary
        Object.Planet _ ->
            text ""

        Object.Minefield field ->
            Explain.area explain (Technology field.technology) [ class "cursor-help shrink-0", attribute "aria-label" field.technology ] [ drawn (Picture.objects.minefield field) ]

        Object.Salvage _ ->
            drawn Picture.objects.salvage

        Object.Packet _ ->
            drawn Picture.objects.packet

        Object.Wormhole _ ->
            drawn Picture.objects.wormhole

        Object.Trader _ ->
            drawn Picture.objects.trader


shipsOf : Fleet -> Subject
shipsOf { owner, number } =
    Ships { owner = owner, number = number }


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


details : Config msg -> Turn -> Object -> Details msg
details { explain, detonate } turn object =
    case object of
        Object.Planet _ ->
            { facts = [], graphs = [] }

        Object.Fleet fleet ->
            fleetDetails explain turn fleet

        Object.Wormhole { destination } ->
            facts_ [ plain ( "Destination", destination |> Maybe.map point |> Maybe.withDefault "Unknown" ) ]

        Object.Trader { warp, met } ->
            { facts = []
            , graphs =
                [ div [ class "flex flex-col gap-2" ]
                    [ if met then
                        text ""

                      else
                        p [] [ text "The trader requests interested parties to send it a fleet with at least 5000kT of minerals on board to be absorbed into the trader. It offers technological assistance in return." ]
                    , p [] [ text ("Trader is traveling at Warp " ++ String.fromInt warp ++ ".") ]
                    ]
                ]
            }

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


{-| As the summary of the original (DrawMineSurvey in mineui.c), and its picture beside the title.
-}
viewPlanet : Config msg -> Int -> Turn -> Planet -> Html msg
viewPlanet ({ select, explain } as config) scale turn planet =
    let
        name =
            if planet.homeworld then
                planet.name ++ " (HW)"

            else
                planet.name

        isOthers =
            planet.owner /= Just turn.player

        between =
            div [ class "flex flex-wrap justify-between gap-x-4" ]
    in
    div [ class "text-sm flex flex-col gap-2" ]
        [ div [ class "flex gap-2 items-center" ]
            [ div [ class "w-20 shrink-0 flex justify-center" ] [ Picture.planet planet.id |> Maybe.map (Picture.view "size-16") |> Maybe.withDefault (text "") ]
            , div [ class "grow min-w-0" ]
                [ div [ class "flex gap-2 items-center" ]
                    [ h2 [ class "text-base font-bold grow text-center" ] [ text name ], starbaseMark explain planet ]
                , case planet.reported of
                    Nothing ->
                        div [ class "opacity-70 text-center" ] [ text "???" ]

                    Just year ->
                        div []
                            [ between
                                [ planet.value |> Maybe.map (viewValue explain planet) |> Maybe.withDefault (text "")
                                , viewPopulation explain turn planet
                                ]
                            , between
                                [ report (turn.year - year)
                                , planet.owner
                                    |> Maybe.andThen (\owner -> flag isOthers (Explain.area explain (Player owner) [ class "text-red-400 cursor-pointer hover:underline" ] [ text (Turn.playerName turn owner) ]))
                                    |> Maybe.withDefault (text "")
                                ]
                            ]
                ]
            ]
        , planet.environment |> Maybe.map (environmentBars explain turn.race planet) |> Maybe.withDefault (text "")
        , if planet.concentration == Nothing && planet.surface == Nothing then
            text ""

          else
            mineralBars config scale planet
        , others select turn (Object.Planet planet)
        ]


starbaseMark : (Explain.Shown -> msg) -> Planet -> Html msg
starbaseMark explain planet =
    if not planet.starbase then
        text ""

    else
        case Maybe.map2 (\owner id -> Starbase { owner = owner, id = id }) planet.owner planet.starbaseId of
            Just subject ->
                Explain.area explain subject [ class "cursor-pointer", Html.Attributes.title planet.starbaseDesign, attribute "aria-label" "Starbase" ] [ Icon.starbase ]

            Nothing ->
                span [ Html.Attributes.title "Starbase" ] [ Icon.starbase ]


{-| Green when the race can live there, and what the player can make of the planet if it is better.
-}
viewValue : (Explain.Shown -> msg) -> Planet -> Int -> Html msg
viewValue explain planet value =
    let
        color amount =
            if amount > 10 || amount == value && amount >= 0 then
                "text-green-400"

            else if amount > 0 then
                "text-yellow-300"

            else
                "text-red-400"

        inPercent amount =
            String.fromInt amount ++ "%"
    in
    Explain.link explain
        (People planet.id)
        [ text "Value: "
        , span [ class (color value) ] [ text (inPercent value) ]
        , case planet.terraformed |> Maybe.map .value |> Maybe.andThen (\best -> flag (best > value) best) of
            Just best ->
                span [ class (color best) ] [ text (" (" ++ inPercent best ++ ")") ]

            Nothing ->
                text ""
        ]


viewPopulation : (Explain.Shown -> msg) -> Turn -> Planet -> Html msg
viewPopulation explain turn planet =
    if planet.owner == Nothing then
        span [] [ text "Uninhabited" ]

    else
        Explain.link explain
            (People planet.id)
            [ text "Population: "
            , span []
                [ text
                    (if planet.owner == Just turn.player then
                        number planet.population

                     else if planet.population > 0 then
                        "±" ++ number planet.population

                     else
                        "???"
                    )
                ]
            ]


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


{-| The colored part is where the race can live, the diamond is the planet, the cross is what it was before any terraforming,
and the line is how far the player can terraform it.
-}
environmentBars : (Explain.Shown -> msg) -> Race -> Planet -> Environment -> Html msg
environmentBars explain race planet environment =
    let
        factor subject name { dark, bright } format range get =
            let
                now =
                    get environment

                best =
                    planet.terraformed |> Maybe.map (.environment >> get) |> Maybe.withDefault now
            in
            graphRow explain
                (Conditions planet.id subject)
                ""
                name
                [ range |> Maybe.map (\{ low, high } -> part "inset-y-px" dark (toFloat low) (toFloat (high - low))) |> Maybe.withDefault (text "")
                , planet.original |> Maybe.map (get >> toFloat >> cross bright) |> Maybe.withDefault (text "")
                , part "top-1/2 -translate-y-1/2 h-0.5" bright (toFloat (min now best)) (toFloat (abs (best - now)))
                , mark bright (percent (toFloat now))
                ]
                (format now)
    in
    graph
        [ factor Explain.Gravity "Gravity" { dark = "bg-blue-900", bright = "bg-blue-400" } Format.gravity race.gravity .gravity
        , factor Explain.Temperature "Temperature" { dark = "bg-red-900", bright = "bg-red-400" } Format.temperature race.temperature .temperature
        , factor Explain.Radiation "Radiation" { dark = "bg-green-900", bright = "bg-green-400" } Format.radiation race.radiation .radiation
        ]


{-| The bar is what is on the surface, then in a darker color what will be mined until next year, with a plus when it is
longer than the scale. The diamond is the concentration.
-}
mineralBars : Config msg -> Int -> Planet -> Html msg
mineralBars config scale planet =
    let
        mineral kind { bar, tip } get =
            let
                present =
                    planet.surface |> Maybe.map get |> Maybe.withDefault 0

                next =
                    present + (planet.mined |> Maybe.map get |> Maybe.withDefault 0)

                width amount =
                    min 100 (toFloat amount * 100 / toFloat scale)
            in
            graphRow config.explain
                (Mineral planet.id kind)
                (Pane.mineralText kind)
                (Orders.cargoName kind)
                (byWidth scale gridLines
                    ++ [ part "inset-y-0.5" (bar ++ " opacity-50") 0 (width next)
                       , part "inset-y-0.5" bar 0 (width present)
                       , planet.concentration
                            |> Maybe.map (\all -> mark tip ("calc(0.5rem + (100% - 1rem) * " ++ String.fromFloat (toFloat (min 100 (get all)) / 100) ++ ")"))
                            |> Maybe.withDefault (text "")
                       ]
                )
                (if next > scale then
                    "+"

                 else
                    ""
                )
    in
    div []
        [ graph
            [ mineral Ironium { bar = "bg-blue-600", tip = "bg-blue-900" } .ironium
            , mineral Boranium { bar = "bg-green-500", tip = "bg-green-800" } .boranium
            , mineral Germanium { bar = "bg-yellow-300", tip = "bg-yellow-600" } .germanium
            ]
        , viewScale config scale
        ]


{-| In how many equal parts the scale is cut, when its bar is this wide, in rem. As in the original there are as many round
numbers as there is room for, each with half of its width around it. Unlike there, the last one is always the scale.
-}
intervals : Float -> Int -> Int
intervals width scale =
    let
        -- A digit of the small text is less than 0.45 rem wide
        room =
            floor (width / (1.5 * 0.45 * toFloat (String.length (String.fromInt scale))))

        unit =
            if scale < 500 then
                10

            else if scale < 1000 then
                50

            else if scale < 2500 then
                100

            else if scale < 7500 then
                250

            else if scale < 15000 then
                500

            else
                1000

        isRound count =
            modBy count scale == 0 && modBy unit (scale // count) == 0
    in
    List.range 2 room |> List.filter isRound |> List.maximum |> Maybe.withDefault 1


{-| Only CSS knows how wide the bar is: it shows one of these. The widths are those of the classes.
-}
byWidth : Int -> (Int -> List (Html msg)) -> List (Html msg)
byWidth scale draw =
    [ ( 0, "@max-[6rem]:block" )
    , ( 6, "@min-[6rem]:@max-[7rem]:block" )
    , ( 7, "@min-[7rem]:@max-[8rem]:block" )
    , ( 8, "@min-[8rem]:@max-[10rem]:block" )
    , ( 10, "@min-[10rem]:@max-[13rem]:block" )
    , ( 13, "@min-[13rem]:@max-[17rem]:block" )
    , ( 17, "@min-[17rem]:@max-[22rem]:block" )
    , ( 22, "@min-[22rem]:@max-[30rem]:block" )
    , ( 30, "@min-[30rem]:block" )
    ]
        |> List.map (\( width, shown ) -> div [ class "hidden absolute inset-0", class shown ] (draw (intervals width scale)))


gridLines : Int -> List (Html msg)
gridLines count =
    List.range 1 (count - 1)
        |> List.map (\step -> div [ class "absolute inset-y-0 w-px bg-base-content/25", style "left" (percent (toFloat step * 100 / toFloat count)) ] [])


{-| As in the original, a click on it chooses another one.
-}
viewScale : Config msg -> Int -> Html msg
viewScale { diamond, setScale } scale =
    let
        ticks count =
            List.range 0 count
                |> List.map (\step -> span [ class "absolute -translate-x-1/2", style "left" (percent (toFloat step * 100 / toFloat count)) ] [ text (String.fromInt (step * scale // count)) ])
    in
    Diamond.menuOf diamond
        { name = "Mineral scale", place = "", look = "w-full text-xs opacity-70 hover:opacity-100 " ++ columns }
        [ span [ class "text-right" ] [ text "kT" ]
        , span [ class "@container relative h-5 pointer-events-none", attribute "data-testid" "scale" ] (byWidth scale ticks)
        ]
        [ List.map (\amount -> { name = String.fromInt amount ++ "kT", isNow = Just (amount == scale), msg = setScale amount }) Settings.mineralScales ]


columns : String
columns =
    "grid grid-cols-[5rem_minmax(0,1fr)_3.5rem] gap-x-2 items-center"


graph : List (Html msg) -> Html msg
graph =
    div [ class "flex flex-col" ]


graphRow : (Explain.Shown -> msg) -> Subject -> String -> String -> List (Html msg) -> String -> Html msg
graphRow explain subject color name parts value =
    Explain.area explain
        subject
        [ class ("w-full h-5 pointer-coarse:h-8 cursor-pointer " ++ columns) ]
        [ span [ class "text-right", class color ] [ text name ]
        , span [ class "@container relative h-full overflow-hidden bg-black border-t border-base-200" ] parts
        , span [ class "text-left whitespace-nowrap" ] [ text value ]
        ]


{-| From the left and of this width, in percent.
-}
part : String -> String -> Float -> Float -> Html msg
part place color left width =
    div [ class "absolute", class place, class color, style "left" (percent left), style "width" (percent width) ] []


mark : String -> String -> Html msg
mark color left =
    div [ class "absolute top-1/2 size-2.5 -translate-1/2 rotate-45 outline outline-white", class color, style "left" left ] []


cross : String -> Float -> Html msg
cross color left =
    div [ class "absolute inset-y-0", style "left" (percent left) ]
        [ div [ class "absolute top-1/2 h-px w-2.5 -translate-1/2", class color ] []
        , div [ class "absolute top-1/2 w-px h-2.5 -translate-1/2", class color ] []
        ]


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
