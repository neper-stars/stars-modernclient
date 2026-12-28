module Command exposing (view)

{-| The command pane of the original: the planet or the fleet of the player that receives the orders.
-}

import Format exposing (number)
import Html exposing (Html, button, div, h2, input, label, li, option, section, select, span, text, ul)
import Html.Attributes as Attributes exposing (attribute, checked, class, classList, disabled, selected, type_, value)
import Html.Events exposing (on, onCheck, onClick, targetValue)
import Json.Decode as Decode
import Map.Object as Object exposing (Object)
import MapMode exposing (MapMode)
import Orders
import Pane
import Picture
import Route
import Turn exposing (Cargo, Economy, Fleet, Installations, Orders, PacketTarget, Planet, PlanetId, PlanetScanner, Starbase, TargetKind(..), TransportOrder, Turn, Waypoint)
import WaypointTask
import ZipOrders exposing (ZipOrder)


{-| `previous` and `next` are the neighbours of the object in the report. `waypoint` is the selected one: 0 is where the
fleet is. `production`, `route` and `fleets` are Nothing when the player cannot change anything. `mode` is what a click on
the map does.
-}
type alias Config msg =
    { select : Object -> msg
    , selectWaypoint : Int -> msg
    , previous : Maybe Object
    , next : Maybe Object
    , waypoint : Int
    , mode : MapMode
    , setMode : MapMode -> msg
    , production : Maybe { change : Planet -> msg, clear : Planet -> msg, packets : Planet -> PacketTarget -> msg }
    , route : Maybe { edit : Route.Edit -> msg, zipOrders : List ZipOrder, customize : List TransportOrder -> msg }
    , fleets :
        Maybe
            { cargo : Fleet -> Object -> msg
            , gift : Planet -> Fleet -> msg
            , ships : Fleet -> Maybe Fleet -> msg
            , splitAll : Fleet -> msg
            , merge : Fleet -> msg
            , rename : Fleet -> msg
            , battlePlan : Fleet -> Int -> msg
            , battlePlans : Fleet -> msg
            }
    }


view : Config msg -> Turn -> Object -> Html msg
view config turn object =
    section [ class "flex flex-col gap-4", attribute "aria-label" "Command pane" ]
        (div []
            [ div [ class "flex gap-3 items-center mb-1" ]
                [ case object of
                    Object.Fleet fleet ->
                        Picture.fleet turn fleet |> Maybe.map (Picture.view "size-16 shrink-0") |> Maybe.withDefault (text "")

                    _ ->
                        text ""
                , h2 [ class "text-lg font-bold min-w-0" ] [ text (Object.name turn object) ]
                ]
            , div [ class "join w-full" ]
                [ neighbour config "Prev" config.previous
                , neighbour config "Next" config.next
                , case ( config.fleets, object ) of
                    ( Just { rename }, Object.Fleet fleet ) ->
                        button [ class "join-item grow btn btn-sm", onClick (rename fleet) ] [ text "Rename" ]

                    _ ->
                        text ""
                ]
            ]
            :: (case object of
                    Object.Planet planet ->
                        Maybe.map2 (planetTiles config turn planet) planet.installations planet.economy |> Maybe.withDefault []

                    Object.Fleet fleet ->
                        Maybe.map2 (fleetTiles config turn fleet) fleet.orders fleet.cargo |> Maybe.withDefault []

                    _ ->
                        []
               )
        )


neighbour : Config msg -> String -> Maybe Object -> Html msg
neighbour { select } name found =
    button
        (class "join-item grow btn btn-sm"
            :: (case found of
                    Just object ->
                        [ onClick (select object) ]

                    Nothing ->
                        [ disabled True ]
               )
        )
        [ text name ]


none : String
none =
    "none"



-- PLANETS


planetTiles : Config msg -> Turn -> Planet -> Installations -> Economy -> List (Html msg)
planetTiles config turn planet installations economy =
    [ Pane.section "Minerals On Hand"
        (div [ class "flex flex-col gap-1" ]
            [ planet.surface
                |> Maybe.map (\{ ironium, boranium, germanium } -> Pane.minerals [ ( "Ironium", ironium ), ( "Boranium", boranium ), ( "Germanium", germanium ) ])
                |> Maybe.withDefault (text "")
            , Pane.rows
                [ ( "Mines"
                  , if economy.orbital then
                        number economy.operatingMines

                    else
                        ofMost installations.mines economy.maxMines
                  )
                , ( "Factories", unlessOrbital economy (ofMost installations.factories economy.maxFactories) )
                ]
            ]
        )
    , Pane.section "Status" (Pane.rows (status planet installations economy))
    , fleetsHere config "Fleets in Orbit" turn (Object.Planet planet)
    , Pane.section "Production" (production config turn planet economy)
    , case economy.starbase of
        Just starbase ->
            Pane.section planet.starbaseDesign
                (div [ class "flex flex-col gap-1" ] [ Pane.rows (starbaseRows turn economy starbase), packetOrders config planet economy starbase ])

        Nothing ->
            Pane.section "< no starbase >" (text "")
    ]


ofMost : Int -> Int -> String
ofMost present most =
    number present ++ " of " ++ number most


unlessOrbital : Economy -> String -> String
unlessOrbital { orbital } value =
    if orbital then
        "n/a"

    else
        value


status : Planet -> Installations -> Economy -> List ( String, String )
status planet { defenses } economy =
    let
        withDefenses value =
            unlessOrbital economy
                (if defenses == 0 then
                    none

                 else
                    value
                )
    in
    [ ( "Population", number planet.population )
    , ( "Resources/Year", ofMost economy.available economy.resources )
    , ( "Scanner Type", economy.scanner |> Maybe.map .name |> Maybe.withDefault none )
    , ( "Scanner Range", economy.scanner |> Maybe.map scannerRange |> Maybe.withDefault none )
    , ( "Defenses", unlessOrbital economy (ofMost defenses economy.maxDefenses) )
    , ( "Defense Type", withDefenses economy.defenseType )
    , ( "Def Coverage", withDefenses (Format.coverage economy.coverage) )
    ]


scannerRange : PlanetScanner -> String
scannerRange { normal, penetrating } =
    if normal == 0 then
        none

    else if penetrating > 0 then
        String.fromInt penetrating ++ "/" ++ String.fromInt normal ++ " l.y."

    else if normal < 100 then
        String.fromInt normal ++ " light years"

    else
        String.fromInt normal ++ " l.y."


planetName : Turn -> PlanetId -> String
planetName turn id =
    Turn.planetWith id turn |> Maybe.map .name |> Maybe.withDefault "Unknown"


production : Config msg -> Turn -> Planet -> Economy -> Html msg
production config turn planet { queue, route, researchGetsLeftovers } =
    div []
        [ if List.isEmpty queue then
            text "--- Queue is Empty ---"

          else
            ul [] (List.map (\item -> li [ class ("flex justify-between gap-2 " ++ Pane.scheduleColor item) ] [ span [] [ text (Format.production item) ], span [ class "shrink-0" ] [ text (Format.schedule item) ] ]) queue)
        , Pane.rows [ ( "Route to", route |> Maybe.map (planetName turn) |> Maybe.withDefault none ) ]
        , if researchGetsLeftovers then
            div [ class "opacity-70" ] [ text "Contribute only leftover resources to research" ]

          else
            text ""
        , case config.production of
            Just { change, clear } ->
                div [ class "join mt-1" ]
                    [ button [ class "join-item btn btn-sm", onClick (change planet) ] [ text "Change" ]
                    , button [ class "join-item btn btn-sm", disabled (List.isEmpty queue), onClick (clear planet) ] [ text "Clear" ]
                    , MapMode.button config.setMode config.mode MapMode.ChooseRoute "Route"
                    ]

            Nothing ->
                text ""
        ]


starbaseRows : Turn -> Economy -> Starbase -> List ( String, String )
starbaseRows turn economy { dock, armor, shields, damage, driver, drivers } =
    let
        unlessZero value format =
            if value == 0 then
                none

            else
                format value
    in
    [ ( "Dock Capacity", dock |> Maybe.map (\capacity -> unlessZero capacity (\some -> number some ++ "kT")) |> Maybe.withDefault "Unlimited" )
    , ( "Armor", unlessZero armor (\value -> String.fromInt value ++ "dp") )
    , ( "Shields", unlessZero shields (\value -> String.fromInt value ++ "dp") )
    , ( "Damage", unlessZero damage (\value -> String.fromInt value ++ "%") )
    , ( "Mass Driver"
      , unlessZero driver
            (\warp ->
                "Warp: "
                    ++ String.fromInt warp
                    ++ (if drivers then
                            "+"

                        else
                            ""
                       )
            )
      )
    , ( "Destination", economy.packets |> Maybe.map (\{ planet, warp } -> planetName turn planet ++ " Warp " ++ String.fromInt warp) |> Maybe.withDefault none )
    ]


{-| A packet can go up to 3 warps faster than the driver throws, and never slower than warp 5 (DrawMassWarpGauge in planetui.c
of the original).
-}
packetOrders : Config msg -> Planet -> Economy -> Starbase -> Html msg
packetOrders config planet economy { driver } =
    case ( config.production, driver > 0 ) of
        ( Just { packets }, True ) ->
            div [ class "flex gap-2 items-center" ]
                [ MapMode.button config.setMode config.mode MapMode.ChooseDestination "Set Dest"
                , case economy.packets of
                    Just target ->
                        gauge { title = "Warp of the packets", least = 5, most = driver + 3, now = target.warp } (\warp -> packets planet { target | warp = warp })

                    Nothing ->
                        text ""
                ]

        _ ->
            text ""



-- FLEETS


fleetTiles : Config msg -> Turn -> Fleet -> Orders -> Cargo -> List (Html msg)
fleetTiles config turn fleet orders cargo =
    [ case Turn.planetAt fleet.position turn of
        Just planet ->
            div [ class "flex justify-between items-center" ]
                [ span [ class "font-bold opacity-70" ] [ text ("Orbiting " ++ planet.name) ]
                , div [ class "join" ]
                    [ button
                        [ class "join-item btn btn-sm"
                        , disabled (planet.owner /= Just turn.player)
                        , onClick (config.select (Object.Planet planet))
                        ]
                        [ text "Goto" ]
                    , config.fleets
                        |> Maybe.map (\actions -> button [ class "join-item btn btn-sm", disabled (orders.cargoCapacity == 0), onClick (actions.cargo fleet (Object.Planet planet)) ] [ text "Transfer" ])
                        |> Maybe.withDefault (text "")
                    ]
                ]

        Nothing ->
            div [ class "font-bold opacity-70" ] [ text "In Deep Space" ]
    , Pane.section "Fleet Waypoints" (waypoints config turn fleet orders cargo)
    , Pane.section "Waypoint Task"
        (WaypointTask.view (config.route |> Maybe.map (\{ edit, zipOrders, customize } -> { set = Route.SetTask >> edit, change = Route.ChangeTask >> edit, zipOrders = zipOrders, customize = customize }))
            turn
            fleet
            (case selectedWaypoint config fleet of
                Just { position, to, task } ->
                    { position = position, target = Just to, task = task }

                Nothing ->
                    { position = fleet.position, target = Nothing, task = orders.here }
            )
        )
    , Pane.section "Fuel & Cargo"
        (div [ class "flex flex-col gap-1" ]
            [ Pane.fuelGauge fleet
            , Pane.cargoGauge fleet
            , Pane.minerals
                [ ( "Ironium", cargo.minerals.ironium )
                , ( "Boranium", cargo.minerals.boranium )
                , ( "Germanium", cargo.minerals.germanium )
                , ( "Colonists", cargo.colonists // 100 )
                ]
            ]
        )
    , Pane.section "Fleet Composition"
        (composition config turn fleet orders)
    , fleetsHere config "Other Fleets Here" turn (Object.Fleet fleet)
    ]


composition : Config msg -> Turn -> Fleet -> Orders -> Html msg
composition config turn fleet orders =
    div [ class "flex flex-col gap-1" ]
        [ Pane.rows
            (List.map (\{ name, ships } -> ( name, number ships )) fleet.composition
                ++ (case config.fleets of
                        Just _ ->
                            []

                        Nothing ->
                            [ ( "Battle Plan", Turn.battlePlanName turn orders.battlePlan ) ]
                   )
                ++ [ ( "Est. Range", orders.range |> Maybe.map (\distance -> number distance ++ " l.y.") |> Maybe.withDefault "Infinite" )
                   , ( "Percent Cloaked"
                     , if orders.cloak == 0 then
                        "None"

                       else
                        String.fromInt orders.cloak ++ "%"
                     )
                   ]
            )
        , case config.fleets of
            Just { battlePlan, battlePlans } ->
                div [ class "flex flex-col gap-1" ]
                    [ span [ class "opacity-70" ] [ text "Battle Plan:" ]
                    , div [ class "flex gap-1" ]
                        [ select
                            [ class "select select-sm grow min-w-0 pointer-coarse:select-md"
                            , attribute "aria-label" "Battle Plan"
                            , on "change" (Decode.andThen (String.toInt >> Maybe.map (battlePlan fleet >> Decode.succeed) >> Maybe.withDefault (Decode.fail "not a plan")) targetValue)
                            ]
                            (List.map (\{ id, strategy } -> option [ value (String.fromInt id), selected (id == orders.battlePlan) ] [ text strategy.name ]) turn.battlePlans)
                        , button [ class "btn btn-sm", onClick (battlePlans fleet) ] [ text "Battle Plans..." ]
                        ]
                    ]

            Nothing ->
                text ""
        , case config.fleets of
            Just { ships, splitAll, merge } ->
                let
                    isAlone =
                        turn.fleets |> List.any (\other -> other.owner == fleet.owner && other.number /= fleet.number && other.position == fleet.position) |> not
                in
                div [ class "join" ]
                    [ button [ class "join-item btn btn-sm", disabled (fleet.ships < 2), onClick (ships fleet Nothing) ] [ text "Split" ]
                    , button [ class "join-item btn btn-sm", disabled (fleet.ships < 2), onClick (splitAll fleet) ] [ text "Split All" ]
                    , button [ class "join-item btn btn-sm", disabled isAlone, onClick (merge fleet) ] [ text "Merge" ]
                    ]

            Nothing ->
                text ""
        ]


{-| Nothing where the fleet is.
-}
selectedWaypoint : Config msg -> Fleet -> Maybe Waypoint
selectedWaypoint { waypoint } fleet =
    if waypoint == 0 then
        Nothing

    else
        fleet.route |> List.drop (waypoint - 1) |> List.head


{-| The selected waypoint tells the flight to it, and the first one, where the fleet is, the flight to the next one.
-}
waypoints : Config msg -> Turn -> Fleet -> Orders -> Cargo -> Html msg
waypoints config turn fleet orders cargo =
    let
        here =
            { name = Turn.planetAt fleet.position turn |> Maybe.map .name |> Maybe.withDefault "", position = fleet.position }

        stops =
            here :: List.map (\{ name, position } -> { name = name, position = position }) fleet.route

        to =
            max 1 config.waypoint

        from =
            stops |> List.drop (to - 1) |> List.head |> Maybe.withDefault here

        line index name =
            li []
                [ button
                    [ class "w-full text-left px-2 cursor-pointer"
                    , classList [ ( "bg-primary text-primary-content", index == config.waypoint ), ( "hover:bg-base-300", index /= config.waypoint ) ]
                    , attribute "aria-pressed"
                        (if index == config.waypoint then
                            "true"

                         else
                            "false"
                        )
                    , onClick (config.selectWaypoint index)
                    ]
                    [ text name ]
                ]
    in
    div [ class "flex flex-col gap-1" ]
        [ ul [ class "bg-base-100 max-h-32 overflow-y-auto" ] (List.indexedMap (\index stop -> line index (Format.waypoint stop)) stops)
        , case fleet.route |> List.drop (to - 1) |> List.head of
            Just waypoint ->
                div []
                    [ Pane.rows
                        ((if config.waypoint == 0 then
                            ( "Next Way Pt", Format.waypoint waypoint )

                          else
                            ( "Coming From", Format.waypoint from )
                         )
                            :: ( "Distance", Format.distance from.position waypoint.position )
                            :: ( "Warp Factor", Orders.warpFactor waypoint )
                            :: [ ( "Travel Time", Orders.timeTo to fleet ) ]
                        )
                    , div
                        [ class "flex justify-between"
                        , classList [ ( "text-red-400", waypoint.fuel > cargo.fuel ) ]
                        ]
                        [ span [ class "opacity-70" ] [ text "Est Fuel Usage" ], span [] [ text (number waypoint.fuel ++ "mg") ] ]
                    ]

            Nothing ->
                Pane.rows [ ( "Next Way Pt", "" ) ]
        , case config.route of
            Just { edit } ->
                div [ class "flex flex-col gap-1" ]
                    [ selectedWaypoint config fleet |> Maybe.map (\waypoint -> div [ class "flex flex-col gap-1" ] [ targetChoice edit config.waypoint turn fleet waypoint, warpGauge edit waypoint ]) |> Maybe.withDefault (text "")
                    , label [ class "flex gap-2 items-center" ]
                        [ input [ type_ "checkbox", class "checkbox checkbox-sm", checked orders.repeat, onCheck (Route.SetRepeat >> edit) ] [], text "Repeat Orders" ]
                    , div [ class "join" ]
                        [ MapMode.button config.setMode config.mode MapMode.AddWaypoints "Add Way Points Mode"
                        , button [ class "join-item btn btn-sm", disabled (selectedWaypoint config fleet == Nothing), onClick (edit (Route.Delete { previous = True })) ] [ text "Delete" ]
                        ]
                    ]

            Nothing ->
                if orders.repeat then
                    div [ class "opacity-70" ] [ text "Repeat Orders" ]

                else
                    text ""
        ]


{-| What is at the waypoint, when there are several things: a fleet moves, and a planet does not.
-}
targetChoice : (Route.Edit -> msg) -> Int -> Turn -> Fleet -> Waypoint -> Html msg
targetChoice edit number_ turn fleet waypoint =
    let
        objects =
            Object.at waypoint.position turn
                |> List.filter (\object -> object /= Object.Fleet fleet)
                |> List.map (\object -> ( Object.name turn object, Route.targetOf object ))

        choices =
            if List.any (Tuple.second >> .kind >> (==) ToPlanet) objects then
                objects

            else
                ( Format.space waypoint.position, { kind = ToSpace, owner = 0, number = 0, position = waypoint.position } ) :: objects

        chosen =
            targetValue
                |> Decode.andThen
                    (\text_ ->
                        case String.toInt text_ |> Maybe.andThen (\index -> List.drop index choices |> List.head) of
                            Just ( _, target ) ->
                                Decode.succeed (edit (Route.Move number_ target))

                            Nothing ->
                                Decode.fail "not in the list"
                    )
    in
    if List.length choices < 2 then
        text ""

    else
        select [ class "select select-sm w-full pointer-coarse:select-md", attribute "aria-label" "Waypoint target", on "change" chosen ]
            (List.indexedMap (\index ( name, target ) -> option [ value (String.fromInt index), selected (target == waypoint.to) ] [ text name ]) choices)


{-| After warp 10 comes the stargate, as in the original.
-}
warpGauge : (Route.Edit -> msg) -> Waypoint -> Html msg
warpGauge edit { warp, stargate } =
    let
        now =
            if stargate then
                11

            else
                warp
    in
    gauge { title = "Warp Factor", least = 0, most = 11, now = now }
        (\chosen ->
            edit
                (Route.SetWarp
                    (if chosen == 11 then
                        { warp = 0, stargate = True }

                     else
                        { warp = chosen, stargate = False }
                    )
                )
        )


{-| It gives its value when the player leaves it, not for each one on the way.
-}
gauge : { title : String, least : Int, most : Int, now : Int } -> (Int -> msg) -> Html msg
gauge { title, least, most, now } toMsg =
    input
        [ type_ "range"
        , class "range range-sm w-full"
        , attribute "aria-label" title
        , Attributes.min (String.fromInt least)
        , Attributes.max (String.fromInt most)
        , value (String.fromInt now)
        , on "change"
            (targetValue |> Decode.andThen (String.toInt >> Maybe.map (toMsg >> Decode.succeed) >> Maybe.withDefault (Decode.fail "not a number")))
        ]
        []


fleetsHere : Config msg -> String -> Turn -> Object -> Html msg
fleetsHere config title turn object =
    let
        -- The fleet and the planet, or the fleet that receives the orders and the other one
        actionsOn other =
            case ( config.fleets, other, object ) of
                ( Just actions, Object.Fleet fleet, Object.Planet planet ) ->
                    if fleet.owner /= turn.player then
                        [ action "Cargo" other (actions.gift planet fleet) ]

                    else if fleet.orders |> Maybe.map (.cargoCapacity >> (<) 0) |> Maybe.withDefault False then
                        [ action "Cargo" other (actions.cargo fleet object) ]

                    else
                        []

                ( Just actions, Object.Fleet present, Object.Fleet fleet ) ->
                    if present.owner == turn.player then
                        [ action "Merge" other (actions.ships fleet (Just present)), action "Cargo" other (actions.cargo fleet other) ]

                    else
                        [ action "Cargo" other (actions.cargo fleet other) ]

                _ ->
                    []

        action name other msg =
            button [ class "btn btn-xs", attribute "aria-label" (name ++ " " ++ Object.name turn other), onClick msg ] [ text name ]

        fleets =
            Object.at (Object.position object) turn |> List.filter (\other -> other /= object && Object.isFleet other)
    in
    if List.isEmpty fleets then
        text ""

    else
        Pane.section title
            (ul [ class "flex flex-col gap-1" ]
                (List.map
                    (\other ->
                        li [ class "flex justify-between items-center gap-1" ]
                            [ button [ class "link link-hover text-left", onClick (config.select other) ] [ text (Object.name turn other) ], span [ class "shrink-0" ] (actionsOn other) ]
                    )
                    fleets
                )
            )
