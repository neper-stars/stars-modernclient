module Report exposing (Kind(..), State, following, init, neighbours, othersAround, starbases, view)

{-| The reports of the original: tables that sort, where a name selects on the map.
-}

import Format exposing (number)
import Html exposing (Html, span, text)
import Html.Attributes exposing (class, title)
import Map.Object as Object exposing (Object)
import Orders
import Table exposing (Column)
import Turn exposing (Battle, Economy, Fleet, Installations, Minerals, Planet, PlanetId(..), Point, ShipClass(..), Turn)
import ZipOrders exposing (ZipOrders)


type Kind
    = Planets
    | Fleets
    | OthersFleets
    | Battles


{-| How each report is sorted.
-}
type alias State =
    { planets : Table.State
    , fleets : Table.State
    , othersFleets : Table.State
    , battles : Table.State
    }


init : State
init =
    { planets = Table.sortedBy "Planet Name", fleets = Table.sortedBy "Fleet Name", othersFleets = Table.sortedBy "Fleet Name", battles = Table.sortedBy "Location" }


{-| `select` is for something of the map, `show` for a place, and `replay` for the recording of a battle.
-}
view : { sort : State -> msg, select : Object -> msg, show : Point -> msg, replay : Battle -> msg } -> ZipOrders -> Turn -> State -> Kind -> Html msg
view { sort, select, show, replay } zips turn state kind =
    case kind of
        Planets ->
            Table.view (\planets -> sort { state | planets = planets })
                (.planet >> Object.Planet >> select)
                (planetColumns turn)
                (planetRows turn)
                state.planets

        Fleets ->
            Table.view (\fleets -> sort { state | fleets = fleets })
                (Object.Fleet >> select)
                (fleetColumns zips turn)
                (ownFleets turn)
                state.fleets

        OthersFleets ->
            Table.view (\othersFleets -> sort { state | othersFleets = othersFleets })
                (Object.Fleet >> select)
                (othersFleetColumns turn)
                (List.filter (\fleet -> fleet.owner /= turn.player) turn.fleets)
                state.othersFleets

        Battles ->
            Table.viewWith (\battles -> sort { state | battles = battles })
                { select = .position >> show, action = Just ( "View", replay ) }
                (battleColumns turn)
                turn.battles
                state.battles


planetRows : Turn -> List PlanetRow
planetRows turn =
    turn.planets
        |> List.filter (\planet -> planet.owner == Just turn.player)
        |> List.filterMap (\planet -> Maybe.map2 (PlanetRow planet) planet.installations planet.economy)


ownFleets : Turn -> List Fleet
ownFleets turn =
    List.filter (\fleet -> fleet.owner == turn.player) turn.fleets


{-| The planets, or the fleets, of the player before and after this one: in the order of the report as in the original,
and without end. Nothing when there is no other.
-}
neighbours : ZipOrders -> Turn -> State -> Object -> ( Maybe Object, Maybe Object )
neighbours zips turn state object =
    let
        objects =
            case object of
                Object.Planet _ ->
                    Table.sortRows (planetColumns turn) state.planets (planetRows turn) |> List.map (.planet >> Object.Planet)

                Object.Fleet _ ->
                    Table.sortRows (fleetColumns zips turn) state.fleets (ownFleets turn) |> List.map Object.Fleet

                _ ->
                    []

        before =
            takeWhile ((/=) object) objects

        others =
            List.drop (List.length before + 1) objects ++ before
    in
    ( List.reverse others |> List.head, List.head others )


{-| The planets of the player that have a starbase with a dock, before and after this one, by their number.
-}
starbases : Turn -> Object -> ( Maybe Object, Maybe Object )
starbases turn object =
    let
        hasDock planet =
            planet.owner == Just turn.player && (planet.economy |> Maybe.andThen .starbase |> Maybe.andThen .dock) /= Nothing

        idOf planet =
            let
                (PlanetId id) =
                    planet.id
            in
            id
    in
    case object of
        Object.Planet present ->
            let
                ( before, after ) =
                    turn.planets
                        |> List.filter (\planet -> hasDock planet && planet.id /= present.id)
                        |> List.sortBy idOf
                        |> List.partition (\planet -> idOf planet < idOf present)

                others =
                    after ++ before |> List.map Object.Planet
            in
            ( List.reverse others |> List.head, List.head others )

        _ ->
            ( Nothing, Nothing )


{-| The fleets of the others before and after the selected one, in the order of their report. Without any, the last one and the
first one.
-}
othersAround : Turn -> State -> Maybe Object -> ( Maybe Object, Maybe Object )
othersAround turn state selected =
    let
        fleets =
            Table.sortRows (othersFleetColumns turn) state.othersFleets (List.filter (\fleet -> fleet.owner /= turn.player) turn.fleets) |> List.map Object.Fleet

        isSelected object =
            Maybe.map (Object.same object) selected == Just True

        before =
            takeWhile (isSelected >> not) fleets

        others =
            List.drop (List.length before + 1) fleets ++ before
    in
    ( List.reverse others |> List.head, List.head others )


{-| The report after this one, as F3 does it.
-}
following : Maybe Kind -> Kind
following kind =
    case kind of
        Nothing ->
            Planets

        Just Planets ->
            Fleets

        Just Fleets ->
            OthersFleets

        Just _ ->
            Battles


takeWhile : (a -> Bool) -> List a -> List a
takeWhile wanted list =
    case list of
        first :: rest ->
            if wanted first then
                first :: takeWhile wanted rest

            else
                []

        [] ->
            []


{-| The planets of the player always have these.
-}
type alias PlanetRow =
    { planet : Planet
    , installations : Installations
    , economy : Economy
    }


fleetColumns : ZipOrders -> Turn -> List (Column Fleet)
fleetColumns zips turn =
    [ Table.words "Fleet Name" "" .name
    , Table.amount "ID" "" (\fleet -> fleet.number + 1) String.fromInt
    , Table.words "Location" "" (location turn)
    , Table.words "Destination" "" (Orders.destination turn)
    , { name = "ETA"
      , description = ""
      , numeric = True
      , key = Orders.years turn >> Table.Amount
      , cell = \fleet -> [ text (Orders.eta turn fleet) ]
      }
    , Table.words "Task" "" (Orders.task (ZipOrders.nameOf zips) turn)
    , Table.amount "Fuel" "" (.cargo >> Maybe.map .fuel >> Maybe.withDefault 0) (\fuel -> number fuel ++ "mg")
    , { name = "Cargo"
      , description = ""
      , numeric = True
      , key = .cargo >> Maybe.map (\cargo -> cargo.minerals.ironium + cargo.minerals.boranium + cargo.minerals.germanium + cargo.colonists // 100) >> Maybe.withDefault 0 >> Table.Amount
      , cell =
            \fleet ->
                case fleet.cargo of
                    Just cargo ->
                        mineralParts cargo.minerals ++ [ cargoPart "Colonists" "" (cargo.colonists // 100) ]

                    Nothing ->
                        []
      }
    , composition
    , { name = "Cloak"
      , description = ""
      , numeric = True
      , key = .orders >> Maybe.map .cloak >> Maybe.withDefault 0 >> Table.Amount
      , cell =
            \{ orders } ->
                case Maybe.withDefault 0 (Maybe.map .cloak orders) of
                    0 ->
                        [ text "--" ]

                    cloak ->
                        [ text (percent cloak) ]
      }
    , Table.words "Battle Plan" "" (.orders >> Maybe.map (.battlePlan >> Turn.battlePlanName turn) >> Maybe.withDefault "")
    , Table.amount "Mass" "" (.orders >> Maybe.map .mass >> Maybe.withDefault 0) number
    ]


othersFleetColumns : Turn -> List (Column Fleet)
othersFleetColumns turn =
    let
        ships name classes =
            Table.amount name "" (shipsOf classes) number
    in
    [ Table.words "Fleet Name" "" (Object.Fleet >> Object.name turn)
    , Table.amount "ID" "" (\fleet -> fleet.number + 1) String.fromInt
    , Table.words "Location" "" (location turn)
    , Table.amount "Warp"
        ""
        (.seen >> Maybe.map .warp >> Maybe.withDefault 0)
        (\warp ->
            if warp == 0 then
                "--"

            else
                String.fromInt warp
        )
    , Table.amount "Mass" "" (.seen >> Maybe.map .mass >> Maybe.withDefault 0) number
    , composition
    , Table.amount "# of Ships" "" .ships number
    , ships "Unarmed" unarmed
    , ships "Scout" [ Scout ]
    , ships "Warship" [ Warship ]
    , ships "Bomber" [ Bomber ]
    , ships "Utility" [ Utility ]
    ]


{-| The left ones are counted as in the original.
-}
battleColumns : Turn -> List (Column Battle)
battleColumns turn =
    let
        count name description get =
            Table.amount name description get number

        ships name classes =
            count name "" (.classes >> List.filter (\( class, _ ) -> List.member class classes) >> List.map Tuple.second >> List.sum)

        left { units, dead } =
            units - dead
    in
    [ Table.words "Location" "Coordinates or planet name where the battle took place" (battleLocation turn)
    , Table.words "SB" "Starbase involved (O = ours, T = theirs)" battleStarbase
    , count "Sides" "number of players that fought" .sides
    , count "Units" "the total number of ships involved, including any starbase" (\{ ours, theirs } -> ours.units + theirs.units)
    , count "Ours" "total number of our ships involved, including any starbase" (.ours >> .units)
    , count "Theirs" "" (.theirs >> .units)
    , ships "Unarmed" unarmed
    , ships "Scout" [ Scout ]
    , ships "Warship" [ Warship ]
    , ships "Bomber" [ Bomber ]
    , ships "Utility" [ Utility ]
    , count "Our Dead" "total number of our ships that were destroyed" (.ours >> .dead)
    , count "Their Dead" "total number of their ships that were destroyed" (.theirs >> .dead)
    , count "Ours Left" "" (.ours >> left)
    , count "Theirs Left" "" (.theirs >> left)
    ]


battleLocation : Turn -> Battle -> String
battleLocation turn battle =
    battle.planet
        |> Maybe.andThen (\id -> Turn.planetWith id turn)
        |> Maybe.map .name
        |> Maybe.withDefault (Format.space battle.position)


battleStarbase : Battle -> String
battleStarbase { ours, theirs } =
    if ours.starbase then
        "O"

    else if theirs.starbase then
        "T"

    else
        ""


unarmed : List ShipClass
unarmed =
    [ Colony, Freighter, Miner, FuelTransport ]


shipsOf : List ShipClass -> Fleet -> Int
shipsOf classes fleet =
    fleet.composition
        |> List.filter (\{ class } -> class |> Maybe.map (\known -> List.member known classes) |> Maybe.withDefault False)
        |> List.map .ships
        |> List.sum


location : Turn -> Fleet -> String
location turn fleet =
    Turn.planetAt fleet.position turn |> Maybe.map .name |> Maybe.withDefault (Format.space fleet.position)


{-| The design with the most ships, and + when there are others.
-}
composition : Column Fleet
composition =
    Table.words "Composition"
        ""
        (\fleet ->
            case List.partition (\{ design } -> design == fleet.primary) fleet.composition of
                ( primary :: _, others ) ->
                    primary.name
                        ++ " "
                        ++ number primary.ships
                        ++ (if List.isEmpty others then
                                ""

                            else
                                "+"
                           )

                _ ->
                    ""
        )


planetColumns : Turn -> List (Column PlanetRow)
planetColumns turn =
    [ Table.words "Planet Name" "" (.planet >> .name)
    , Table.words "Starbase" "" (.planet >> .starbaseDesign)
    , Table.amount "Population" "Current population." (.planet >> .population) number
    , Table.amount "Cap" "Percentage of planetary population capacity." (.planet >> Turn.capacity) percent
    , { name = "Value"
      , description = "Shows the maximum population percentage relative to maximum growth under optimal conditions (100%). An accompanying number in parentheses indicates the value after terraforming using your current technology."
      , numeric = True
      , key = \{ planet } -> Table.Amount (Maybe.withDefault 0 planet.value)
      , cell = \{ planet } -> [ text (Format.value (Maybe.withDefault 0 planet.value) planet.terraformed) ]
      }
    , Table.words "Production" "The item at the top of that planet's production queue." (.economy >> .queue >> List.filter (\item -> item.last > 0) >> List.head >> Maybe.map Format.production >> Maybe.withDefault "--- Queue is Empty ---")
    , Table.amount "Mine" "Number of mines in existence." (.installations >> .mines) number
    , Table.amount "Fact" "Number of factories in existence." (.installations >> .factories) number
    , { name = "Defense"
      , description = "Def Coverage"
      , numeric = True
      , key = \{ economy } -> Table.Amount (round (economy.coverage * 10000))
      , cell = \{ economy } -> [ text (Format.coverage economy.coverage) ]
      }
    , minerals "Minerals" "Number in kT of each type of Mineral on the planet surface." (.planet >> .surface)
    , minerals "Mining Rate" "Mining rate of each mineral in kT/year." (.planet >> .mined)
    , minerals "Min Conc" "Mineral concentration for each type of mineral." (.planet >> .concentration)
    , Table.amount "Resources" "Total resources generated by the planet." (.economy >> .resources) number
    , Table.words "Driver Dest"
        "Destination for the starbase's mass driver."
        (.economy >> .packets >> Maybe.map (\{ planet, warp } -> planetName turn planet ++ " Warp " ++ String.fromInt warp) >> Maybe.withDefault "")
    , Table.words "Routing Dest" "Destination planet for ships routed from production." (.economy >> .route >> Maybe.map (planetName turn) >> Maybe.withDefault "")
    ]


percent : Int -> String
percent value =
    String.fromInt value ++ "%"


planetName : Turn -> PlanetId -> String
planetName turn id =
    Turn.planetWith id turn |> Maybe.map .name |> Maybe.withDefault "Unknown"


minerals : String -> String -> (PlanetRow -> Maybe Minerals) -> Column PlanetRow
minerals name description get =
    let
        known =
            get >> Maybe.withDefault { ironium = 0, boranium = 0, germanium = 0 }
    in
    { name = name
    , description = description
    , numeric = True
    , key = \row -> known row |> (\{ ironium, boranium, germanium } -> Table.Amount (ironium + boranium + germanium))
    , cell = known >> mineralParts
    }


mineralParts : Minerals -> List (Html msg)
mineralParts { ironium, boranium, germanium } =
    [ cargoPart "Ironium" "text-blue-400" ironium
    , cargoPart "Boranium" "text-green-400" boranium
    , cargoPart "Germanium" "text-yellow-300" germanium
    ]


cargoPart : String -> String -> Int -> Html msg
cargoPart label color value =
    span [ class "inline-block min-w-12 text-right", class color, title label ] [ text (number value) ]
