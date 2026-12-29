module Command exposing (view)

{-| The command pane of the original: the planet or the fleet of the player that receives the orders.
-}

import Diamond
import Explain exposing (Subject(..))
import Format exposing (number)
import Html exposing (Html, button, div, input, label, li, option, section, select, span, text, ul)
import Html.Attributes as Attributes exposing (attribute, checked, class, classList, disabled, selected, type_, value)
import Html.Events exposing (on, onCheck, onClick, targetValue)
import Json.Decode as Decode
import Map.Object as Object exposing (Object)
import MapMode exposing (MapMode)
import Orders
import Pane
import Picture
import Route
import Tiles exposing (Tile)
import Turn exposing (Cargo, CargoKind(..), Economy, Fleet, Installations, Orders, PacketTarget, Planet, PlanetId, PlanetScanner, Starbase, TargetKind(..), TransportOrder, Turn, Waypoint)
import WaypointTask
import ZipOrders exposing (ZipOrder)


{-| `previous` and `next` are the neighbours of the object in the report, and `starbases` those of a planet that have a starbase. `waypoint` is the selected one: 0 is where the
fleet is. `production`, `route` and `fleets` are Nothing when the player cannot change anything. `mode` is what a click on
the map does. `other` is the chosen one of the fleets at the same place. `small` is for
the shorter tiles of small screens.
-}
type alias Config msg =
    { select : Object -> msg
    , explain : Explain.Shown -> msg
    , tiles : { arrangement : Tiles.Arrangement, drag : Maybe Tiles.Drag, toMsg : Tiles.Msg -> msg, handle : Tile -> List (Html.Attribute msg) }
    , small : Bool
    , other : Maybe Object
    , chooseOther : Object -> msg
    , selectWaypoint : Int -> msg
    , previous : Maybe Object
    , next : Maybe Object
    , starbases : ( Maybe Object, Maybe Object )
    , waypoint : Int
    , mode : MapMode
    , setMode : MapMode -> msg
    , diamond : Diamond.Config msg
    , production : Maybe { change : Planet -> msg, clear : Planet -> msg, packets : Planet -> PacketTarget -> msg }
    , route : Maybe { edit : Route.Edit -> msg, zipOrders : List ZipOrder, customize : List TransportOrder -> msg }
    , fleets :
        Maybe
            { cargo : Fleet -> Object -> msg
            , jettison : Fleet -> msg
            , hold : Fleet -> Maybe msg
            , fuel : { pull : Fleet -> Fleet -> Int -> msg, end : msg }
            , gift : Planet -> Fleet -> msg
            , ships : Fleet -> Maybe Fleet -> msg
            , splitAll : Fleet -> msg
            , merge : Fleet -> msg
            , rename : Fleet -> msg
            , battlePlan : Fleet -> Int -> msg
            , battlePlans : Fleet -> msg
            }
    }


{-| The tiles that the player has in one of the panels.
-}
view : Config msg -> Turn -> Object -> Tiles.Panel -> Html msg
view config turn object panel =
    section
        [ attribute "aria-label"
            (case panel of
                Tiles.LeftPanel ->
                    "Command pane"

                Tiles.RightPanel ->
                    "Right panel"

                Tiles.BottomPanel ->
                    "Bottom panel"
            )
        ]
        [ Tiles.view { toMsg = config.tiles.toMsg, drag = config.tiles.drag, handle = config.tiles.handle }
            panel
            config.tiles.arrangement
            (case object of
                Object.Planet planet ->
                    Maybe.map2 (planetTile config turn planet) planet.installations planet.economy |> Maybe.withDefault (\_ -> onlyName turn object)

                Object.Fleet fleet ->
                    Maybe.map2 (fleetTile config turn fleet) fleet.orders fleet.cargo |> Maybe.withDefault (\_ -> onlyName turn object)

                _ ->
                    \_ -> onlyName turn object
            )
        ]


onlyName : Turn -> Object -> Tiles.Content msg
onlyName turn object =
    { title = Object.name turn object, main = True, content = text "" }


tile : String -> List (Html msg) -> Tiles.Content msg
tile title content =
    { title = title, main = False, content = div [ class "flex flex-col gap-1" ] content }


{-| The buttons of a tile, on one line.
-}
actions : List (Html msg) -> Html msg
actions =
    div [ class "flex flex-wrap gap-1 mt-0.5" ]


{-| Nothing when it is not possible now.
-}
action : String -> Maybe msg -> Html msg
action name msg =
    button [ class "grow btn btn-xs pointer-coarse:btn-sm", msg |> Maybe.map onClick |> Maybe.withDefault (disabled True) ] [ text name ]


{-| With Shift, it goes to a starbase, if there is another one.
-}
move : String -> Maybe msg -> Maybe msg -> Html msg
move name one withShift =
    case one of
        Just msg ->
            button
                [ class "grow btn btn-xs pointer-coarse:btn-sm"
                , on "click"
                    (Decode.field "shiftKey" Decode.bool
                        |> Decode.map
                            (\shift ->
                                if shift then
                                    Maybe.withDefault msg withShift

                                else
                                    msg
                            )
                    )
                ]
                [ text name ]

        Nothing ->
            action name Nothing


listHeight : Config msg -> String
listHeight { small } =
    if small then
        "min-h-15.5 max-h-15.5"

    else
        "min-h-20.5 max-h-32"


only : Bool -> msg -> Maybe msg
only possible msg =
    if possible then
        Just msg

    else
        Nothing


{-| The picture, and the buttons beside it.
-}
identityTile : Config msg -> Turn -> Object -> Maybe (Html msg) -> List (Html msg) -> Tiles.Content msg
identityTile { select, previous, next, starbases } turn object picture others =
    { title = Object.name turn object
    , main = True
    , content =
        div [ class "flex gap-2 items-center" ]
            [ picture |> Maybe.withDefault (text "")
            , div [ class "grow flex flex-wrap gap-1" ]
                (move "Prev" (Maybe.map select previous) (Maybe.map select (Tuple.first starbases))
                    :: move "Next" (Maybe.map select next) (Maybe.map select (Tuple.second starbases))
                    :: others
                )
            ]
    }


none : String
none =
    "none"



-- PLANETS


planetTile : Config msg -> Turn -> Planet -> Installations -> Economy -> Tile -> Tiles.Content msg
planetTile config turn planet installations economy wanted =
    case wanted of
        Tiles.Minerals ->
            tile "Minerals On Hand"
                [ planet.surface
                    |> Maybe.map
                        (\{ ironium, boranium, germanium } ->
                            Pane.minerals (\name amount -> Explain.link config.explain (Mineral planet.id (kindOf name)) [ amount ])
                                [ ( "Ironium", ironium ), ( "Boranium", boranium ), ( "Germanium", germanium ) ]
                        )
                    |> Maybe.withDefault (text "")
                , Pane.rowsOf
                    [ Explain.row config.explain
                        (Mines planet.id)
                        ( "Mines"
                        , if economy.orbital then
                            number economy.operatingMines

                          else
                            ofMost installations.mines economy.maxMines
                        )
                    , Explain.row config.explain (Factories planet.id) ( "Factories", unlessOrbital economy (ofMost installations.factories economy.maxFactories) )
                    ]
                ]

        Tiles.Status ->
            tile "Status" [ Pane.rowsOf (status config planet installations economy) ]

        Tiles.Orbit ->
            tile "Fleets in Orbit" (fleetsHere config turn (Object.Planet planet))

        Tiles.Production ->
            tile "Production" (production config turn planet economy)

        Tiles.Starbase ->
            case economy.starbase of
                Just starbase ->
                    tile planet.starbaseDesign [ Pane.rowsOf (starbaseRows config turn planet economy starbase), packetOrders config planet economy starbase ]

                Nothing ->
                    { title = "< no starbase >", main = False, content = text "" }

        _ ->
            identityTile config turn (Object.Planet planet) (Picture.planet planet.id |> Maybe.map (Picture.view "size-16 shrink-0")) []


kindOf : String -> CargoKind
kindOf name =
    [ Ironium, Boranium ] |> List.filter (Orders.cargoName >> (==) name) |> List.head |> Maybe.withDefault Germanium


ofMost : Int -> Int -> String
ofMost present most =
    number present ++ " of " ++ number most


unlessOrbital : Economy -> String -> String
unlessOrbital { orbital } value =
    if orbital then
        "n/a"

    else
        value


status : Config msg -> Planet -> Installations -> Economy -> List ( Html msg, Html msg )
status { explain } planet { defenses } economy =
    let
        technology name row =
            if name == "" then
                plain row

            else
                Explain.row explain (Technology name) row

        scanner =
            economy.scanner |> Maybe.map .name |> Maybe.withDefault ""

        withDefenses value =
            unlessOrbital economy
                (if defenses == 0 then
                    none

                 else
                    value
                )
    in
    [ Explain.row explain (People planet.id) ( "Population", number planet.population )
    , Explain.row explain (Resources planet.id) ( "Resources/Year", ofMost economy.available economy.resources )
    , technology scanner ( "Scanner Type", economy.scanner |> Maybe.map .name |> Maybe.withDefault none )
    , technology scanner ( "Scanner Range", economy.scanner |> Maybe.map scannerRange |> Maybe.withDefault none )
    , plain ( "Defenses", unlessOrbital economy (ofMost defenses economy.maxDefenses) )
    , technology economy.defenseType ( "Defense Type", withDefenses economy.defenseType )
    , technology economy.defenseType ( "Def Coverage", withDefenses (Format.coverage economy.coverage) )
    ]


plain : ( String, String ) -> ( Html msg, Html msg )
plain =
    Tuple.mapBoth text text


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


production : Config msg -> Turn -> Planet -> Economy -> List (Html msg)
production config turn planet { queue, route, researchGetsLeftovers } =
    [ div
        [ class "list-box px-1"
        , class (listHeight config)
        ]
        [ if List.isEmpty queue then
            text "--- Queue is Empty ---"

          else
            ul [] (List.map (\item -> li [ class ("flex justify-between gap-2 " ++ Pane.scheduleColor item) ] [ span [] [ text (Format.production item) ], span [ class "shrink-0" ] [ text (Format.schedule item) ] ]) queue)
        ]
    , Pane.rows [ ( "Route to", route |> Maybe.map (planetName turn) |> Maybe.withDefault none ) ]
    , if researchGetsLeftovers then
        div [ class "opacity-70" ] [ text "Contribute only leftover resources to research" ]

      else
        text ""
    , case config.production of
        Just { change, clear } ->
            actions
                [ action "Change" (Just (change planet))
                , action "Clear" (only (not (List.isEmpty queue)) (clear planet))
                , MapMode.button config.setMode config.mode MapMode.ChooseRoute "Route"
                ]

        Nothing ->
            text ""
    ]


starbaseRows : Config msg -> Turn -> Planet -> Economy -> Starbase -> List ( Html msg, Html msg )
starbaseRows { explain } turn planet economy { dock, armor, shields, damage, driver, drivers } =
    let
        design =
            planet.starbaseId |> Maybe.map (\id -> Explain.row explain (Explain.Starbase { owner = turn.player, id = id })) |> Maybe.withDefault plain

        -- The parts have their warp in their name
        driverRow =
            turn.starbaseDesigns
                |> List.filter (.id >> Just >> (==) planet.starbaseId)
                |> List.concatMap (.slots >> Maybe.withDefault [])
                |> List.map .part
                |> List.filter (\part -> String.contains "Driver" part && String.endsWith (" " ++ String.fromInt driver) part)
                |> List.head
                |> Maybe.map (Technology >> Explain.row explain)
                |> Maybe.withDefault plain

        unlessZero value format =
            if value == 0 then
                none

            else
                format value
    in
    [ plain ( "Dock Capacity", dock |> Maybe.map (\capacity -> unlessZero capacity (\some -> number some ++ "kT")) |> Maybe.withDefault "Unlimited" )
    , design ( "Armor", unlessZero armor (\value -> String.fromInt value ++ "dp") )
    , design ( "Shields", unlessZero shields (\value -> String.fromInt value ++ "dp") )
    , design ( "Damage", unlessZero damage (\value -> String.fromInt value ++ "%") )
    , driverRow
        ( "Mass Driver"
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
    , plain ( "Destination", economy.packets |> Maybe.map (\target -> planetName turn target.planet ++ " Warp " ++ String.fromInt target.warp) |> Maybe.withDefault none )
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


fleetTile : Config msg -> Turn -> Fleet -> Orders -> Cargo -> Tile -> Tiles.Content msg
fleetTile config turn fleet orders cargo wanted =
    case wanted of
        Tiles.Location ->
            case Turn.planetAt fleet.position turn of
                Just planet ->
                    tile ("Orbiting " ++ planet.name)
                        [ actions
                            [ action "Goto" (only (planet.owner == Just turn.player) (config.select (Object.Planet planet)))
                            , config.fleets
                                |> Maybe.map (\orders_ -> action "Transfer" (only (orders.cargoCapacity > 0) (orders_.cargo fleet (Object.Planet planet))))
                                |> Maybe.withDefault (text "")
                            ]
                        ]

                Nothing ->
                    let
                        isEmpty =
                            Object.at fleet.position turn |> List.any Object.isMinerals |> not
                    in
                    tile "In Deep Space"
                        [ config.fleets
                            |> Maybe.map (\{ jettison } -> actions [ action "Jettison" (only isEmpty (jettison fleet)) ])
                            |> Maybe.withDefault (text "")
                        ]

        Tiles.Waypoints ->
            tile "Fleet Waypoints" [ waypoints config turn fleet orders cargo ]

        Tiles.WaypointTask ->
            tile "Waypoint Task"
                [ WaypointTask.view (config.route |> Maybe.map (\{ edit, zipOrders, customize } -> { set = Route.SetTask >> edit, change = Route.ChangeTask >> edit, zipOrders = zipOrders, customize = customize, diamond = config.diamond }))
                    turn
                    fleet
                    (case selectedWaypoint config fleet of
                        Just { position, to, task } ->
                            { position = position, target = Just to, task = task }

                        Nothing ->
                            { position = fleet.position, target = Nothing, task = orders.here }
                    )
                ]

        Tiles.FuelAndCargo ->
            tile "Fuel & Cargo"
                [ Pane.fuelGauge fleet
                , cargoButton config fleet (Pane.cargoGauge fleet)
                , if config.small then
                    text ""

                  else
                    Pane.minerals (always identity)
                        [ ( "Ironium", cargo.minerals.ironium )
                        , ( "Boranium", cargo.minerals.boranium )
                        , ( "Germanium", cargo.minerals.germanium )
                        , ( "Colonists", cargo.colonists // 100 )
                        ]
                ]

        Tiles.Composition ->
            tile "Fleet Composition" [ composition config turn fleet orders ]

        Tiles.OtherFleets ->
            tile "Other Fleets Here" (fleetsHere config turn (Object.Fleet fleet))

        _ ->
            identityTile config
                turn
                (Object.Fleet fleet)
                (Picture.fleet turn fleet |> Maybe.map (Picture.withPluses (List.length fleet.composition - 1)))
                [ config.fleets |> Maybe.map (\{ rename } -> action "Rename" (Just (rename fleet))) |> Maybe.withDefault (text "") ]


{-| A click on the gauge of the cargo opens the transfer, as in the original.
-}
cargoButton : Config msg -> Fleet -> Html msg -> Html msg
cargoButton config fleet content =
    opens (config.fleets |> Maybe.andThen (\{ hold } -> hold fleet)) content


opens : Maybe msg -> Html msg -> Html msg
opens opening content =
    case opening of
        Just msg ->
            button [ type_ "button", class "w-full cursor-pointer", onClick msg ] [ content ]

        Nothing ->
            content


composition : Config msg -> Turn -> Fleet -> Orders -> Html msg
composition config turn fleet orders =
    div [ class "flex flex-col gap-1" ]
        [ div [ class "list-box px-1", class (listHeight config) ]
            [ Pane.rowsOf
                (List.map (\{ design, name, ships } -> ( Explain.link config.explain (Ship { owner = fleet.owner, id = design }) [ text name ], text (number ships) )) fleet.composition)
            ]
        , Pane.rows
            ((case config.fleets of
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
                            [ class "select select-xs grow min-w-0 pointer-coarse:select-md"
                            , attribute "aria-label" "Battle Plan"
                            , on "change" (Decode.andThen (String.toInt >> Maybe.map (battlePlan fleet >> Decode.succeed) >> Maybe.withDefault (Decode.fail "not a plan")) targetValue)
                            ]
                            (List.map (\{ id, strategy } -> option [ value (String.fromInt id), selected (id == orders.battlePlan) ] [ text strategy.name ]) turn.battlePlans)
                        , button [ class "btn btn-xs pointer-coarse:btn-sm", onClick (battlePlans fleet) ] [ text "Battle Plans..." ]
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
                actions
                    [ action "Split" (only (fleet.ships > 1) (ships fleet Nothing))
                    , action "Split All" (only (fleet.ships > 1) (splitAll fleet))
                    , action "Merge" (only (not isAlone) (merge fleet))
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

        -- Coordinates stay on one line
        together =
            String.replace ", " ",\u{00A0}"

        from =
            stops |> List.drop (to - 1) |> List.head |> Maybe.withDefault here

        line index name =
            li []
                [ button
                    [ class "w-full text-left px-2 cursor-pointer"
                    , classList [ ( "bg-primary text-primary-content", index == config.waypoint ), ( "hover:bg-base-100", index /= config.waypoint ) ]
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
        [ ul
            [ class "list-box"
            , class (listHeight config)
            ]
            (List.indexedMap (\index stop -> line index (Format.waypoint stop)) stops)
        , case fleet.route |> List.drop (to - 1) |> List.head of
            Just waypoint ->
                div []
                    [ Pane.rows
                        ((if config.waypoint == 0 then
                            ( "Next Way Pt", Format.waypoint waypoint |> together )

                          else
                            ( "Coming From", Format.waypoint from |> together )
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
                    [ selectedWaypoint config fleet |> Maybe.map (\waypoint -> warpGauge edit waypoint) |> Maybe.withDefault (text "")
                    , div [ class "flex justify-between items-center" ]
                        [ label [ class "flex gap-2 items-center" ]
                            [ input [ type_ "checkbox", class "checkbox checkbox-sm", checked orders.repeat, onCheck (Route.SetRepeat >> edit) ] [], text "Repeat Orders" ]
                        , selectedWaypoint config fleet |> Maybe.map (targetMenu config.diamond edit config.waypoint turn fleet) |> Maybe.withDefault (text "")
                        ]
                    , actions
                        [ MapMode.button config.setMode config.mode MapMode.AddWaypoints "Add Way Points Mode"
                        , action "Delete" (only (selectedWaypoint config fleet /= Nothing) (edit (Route.Delete { previous = True })))
                        ]
                    ]

            Nothing ->
                if orders.repeat then
                    div [ class "opacity-70" ] [ text "Repeat Orders" ]

                else
                    text ""
        ]


{-| What is at the waypoint: a fleet moves, and a planet does not. First the planet or the space, then the fleets, then the
rest.
-}
targetMenu : Diamond.Config msg -> (Route.Edit -> msg) -> Int -> Turn -> Fleet -> Waypoint -> Html msg
targetMenu diamond edit number_ turn fleet waypoint =
    let
        objects =
            Object.at waypoint.position turn |> List.filter ((/=) (Object.Fleet fleet))

        ( planets, others ) =
            List.partition Object.isPlanet objects

        ( fleets, rest ) =
            List.partition Object.isFleet others

        entry ( name, target ) =
            { name = name, isNow = Just (target == waypoint.to), msg = edit (Route.Move number_ target) }

        ofObjects =
            List.map (\object -> entry ( Object.name turn object, Route.targetOf object ))
    in
    Diamond.view diamond
        "Waypoint target"
        [ if List.isEmpty planets then
            [ entry ( Format.space waypoint.position, { kind = ToSpace, owner = 0, number = 0, position = waypoint.position } ) ]

          else
            ofObjects planets
        , ofObjects fleets
        , ofObjects rest
        ]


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


{-| A list to choose one from, then what can be done with it, as in the original. `object` is the planet or the fleet of the
pane.
-}
fleetsHere : Config msg -> Turn -> Object -> List (Html msg)
fleetsHere config turn object =
    let
        fleets =
            Object.at (Object.position object) turn |> List.filter (\other -> other /= object && (Object.isFleet other || (Object.isFleet object && Object.isMinerals other)))

        chosen =
            case List.filter (\other -> Maybe.map (Object.same other) config.other == Just True) fleets of
                other :: _ ->
                    Just other

                [] ->
                    List.head fleets

        isChosen other =
            chosen == Just other

        toOther =
            Decode.andThen
                (String.toInt
                    >> Maybe.andThen (\index -> List.drop index fleets |> List.head)
                    >> Maybe.map (config.chooseOther >> Decode.succeed)
                    >> Maybe.withDefault (Decode.fail "not in the list")
                )
                targetValue

        transfer orders other =
            case ( object, other ) of
                ( Object.Planet planet, Object.Fleet fleet ) ->
                    if fleet.owner /= turn.player then
                        Just (orders.gift planet fleet)

                    else
                        only (fleet.orders |> Maybe.map (.cargoCapacity >> (<) 0) |> Maybe.withDefault False) (orders.cargo fleet object)

                ( Object.Fleet fleet, _ ) ->
                    Just (orders.cargo fleet other)

                _ ->
                    Nothing

        -- As in the original, a drag in the gauge of the fuel moves it between two fleets of the player, and a click on the
        -- one of the cargo opens the transfer
        gaugesOf other =
            case config.fleets of
                Just orders ->
                    [ case object of
                        Object.Fleet fleet ->
                            if other.owner == turn.player then
                                Pane.fuelSlider { pull = orders.fuel.pull fleet other, end = orders.fuel.end } other

                            else
                                Pane.fuelGauge other

                        _ ->
                            Pane.fuelGauge other
                    , opens (transfer orders (Object.Fleet other)) (Pane.cargoGauge other)
                    ]

                Nothing ->
                    [ Pane.fuelGauge other, Pane.cargoGauge other ]

        merge orders other =
            case ( object, other ) of
                ( Object.Fleet fleet, Object.Fleet present ) ->
                    only (present.owner == turn.player) (orders.ships fleet (Just present))

                _ ->
                    Nothing
    in
    [ select
        [ class "select select-xs w-full pointer-coarse:select-md"
        , attribute "aria-label" "Fleet"
        , disabled (List.isEmpty fleets)
        , on "change" toOther
        ]
        (List.indexedMap (\index other -> option [ value (String.fromInt index), selected (isChosen other) ] [ text (Object.name turn other) ]) fleets)
    , case ( chosen, config.small ) of
        ( Just (Object.Fleet fleet), False ) ->
            div [ class "flex flex-col gap-1 empty:hidden" ] (gaugesOf fleet)

        _ ->
            text ""
    , actions
        (action "Goto" (Maybe.map config.select chosen)
            :: (case config.fleets of
                    Just orders ->
                        [ if Object.isFleet object then
                            action "Merge" (Maybe.andThen (merge orders) chosen)

                          else
                            text ""
                        , action "Cargo" (Maybe.andThen (transfer orders) chosen)
                        ]

                    Nothing ->
                        []
               )
        )
    ]
