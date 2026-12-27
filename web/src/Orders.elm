module Orders exposing (describe, destination, eta, task, timeTo, warpFactor, years)

{-| What a fleet of the player will do next, in the words of the original: PszGetDestName, PszGetETA and
PszGetTaskName of report.c.
-}

import Format
import Turn exposing (CargoKind(..), Fleet, Task(..), TransportAction(..), TransportOrder, Turn, Waypoint)


none : String
none =
    "--"


type Next
    = Stays
    | Delayed
    | Goes Waypoint


next : Turn -> Fleet -> Next
next turn fleet =
    case ( fleet.route, fleet.orders |> Maybe.andThen .here ) of
        ( [], _ ) ->
            Stays

        ( waypoint :: _, here ) ->
            case here of
                Just (Transport list) ->
                    if waits list then
                        Delayed

                    else
                        Goes waypoint

                Just (LayMines _) ->
                    Delayed

                Just Merge ->
                    Stays

                Just Scrap ->
                    Stays

                Just Colonize ->
                    if Turn.planetAt fleet.position turn == Nothing then
                        Goes waypoint

                    else
                        Stays

                _ ->
                    Goes waypoint


waits : List TransportOrder -> Bool
waits =
    List.any (\{ action } -> action == WaitFor)


destination : Turn -> Fleet -> String
destination turn fleet =
    case next turn fleet of
        Stays ->
            none

        Delayed ->
            "(Delayed)"

        Goes waypoint ->
            Format.waypoint waypoint


eta : Turn -> Fleet -> String
eta turn fleet =
    case next turn fleet of
        Goes waypoint ->
            if waypoint.stargate then
                "Use Stargate"

            else
                travelTime waypoint

        _ ->
            none


{-| Nothing for a stargate: we do not check yet if it is good enough for the fleet.
-}
travelTime : Waypoint -> String
travelTime waypoint =
    case ( waypoint.stargate, waypoint.years ) of
        ( True, _ ) ->
            ""

        ( False, Just time ) ->
            String.fromInt time ++ "y"

        ( False, Nothing ) ->
            "Never"


{-| From where the fleet is to its nth waypoint.
-}
timeTo : Int -> Fleet -> String
timeTo count fleet =
    let
        legs =
            List.take count fleet.route
    in
    if List.any .stargate legs then
        ""

    else if List.any (\leg -> leg.years == Nothing) legs then
        "Never"

    else
        case legs |> List.filterMap .years |> List.sum of
            1 ->
                "1 year"

            total ->
                String.fromInt total ++ " years"


warpFactor : Waypoint -> String
warpFactor { warp, stargate } =
    if stargate then
        "Use Stargate"

    else if warp == 0 then
        "Stopped!"

    else
        "Warp " ++ String.fromInt warp


{-| To sort by time: first those that go nowhere, and last those that never arrive.
-}
years : Turn -> Fleet -> Int
years turn fleet =
    case next turn fleet of
        Goes waypoint ->
            if waypoint.stargate then
                1

            else
                Maybe.withDefault 32000 waypoint.years

        _ ->
            0


{-| The task where the fleet is when it stays for it, else the one of the next waypoint.
-}
task : Turn -> Fleet -> String
task turn fleet =
    let
        here =
            fleet.orders |> Maybe.andThen .here

        shown =
            case ( next turn fleet, here ) of
                ( Goes _, Just Route ) ->
                    here

                ( Goes _, Just Colonize ) ->
                    here

                ( Goes waypoint, _ ) ->
                    waypoint.task

                _ ->
                    here
    in
    shown |> Maybe.map describe |> Maybe.withDefault none


describe : Task -> String
describe order =
    case order of
        Transport list ->
            transport list

        Colonize ->
            "Colonize"

        RemoteMine ->
            "Remote Mining"

        Merge ->
            "Merge with Fleet"

        Scrap ->
            "Scrap Fleet"

        LayMines (Just time) ->
            "Lay Mine Field " ++ String.fromInt time ++ "y"

        LayMines Nothing ->
            "Lay Mine Field"

        Patrol (Just range) ->
            "Patrol " ++ String.fromInt range ++ "ly"

        Patrol Nothing ->
            "Patrol"

        Route ->
            "Route"

        Transfer ->
            "Transfer Fleet"


{-| The common sets have a name, and one order stands for the others: the last action of this list, and the last
cargo that has it.
-}
transport : List TransportOrder -> String
transport list =
    let
        action cargo =
            list |> List.filter (\order -> order.cargo == cargo) |> List.head |> Maybe.map .action

        first =
            action Ironium

        common =
            action Fuel
                == Just LoadDunnage
                && (action Colonists == Nothing || (action Colonists == Just UnloadAll && first == Just UnloadAll))
                && (action Boranium == first)
                && (action Germanium == first)

        with wanted =
            [ Fuel, Colonists, Germanium, Boranium, Ironium ]
                |> List.concatMap (\cargo -> List.filter (\order -> order.cargo == cargo && order.action == wanted) list)
    in
    case ( common, first ) of
        ( True, Just LoadAll ) ->
            "QuikLoad"

        ( True, Just UnloadAll ) ->
            "QuikDrop"

        ( True, Just WaitFor ) ->
            "WaitLoad"

        _ ->
            [ SetWaypointTo, SetAmountTo, LoadDunnage, WaitFor, FillTo, UnloadExactly, LoadExactly, UnloadAll, LoadAll ]
                |> List.concatMap with
                |> List.head
                |> Maybe.map transportOrder
                |> Maybe.withDefault "Transport"


transportOrder : TransportOrder -> String
transportOrder { cargo, action, amount } =
    let
        exactly =
            " "
                ++ String.fromInt amount
                ++ (if cargo == Fuel then
                        "mg"

                    else
                        "kT"
                   )

        percent =
            " " ++ String.fromInt amount ++ "%"
    in
    case action of
        LoadAll ->
            "Load All Available"

        UnloadAll ->
            "Unload All"

        LoadExactly ->
            "Load Exactly" ++ exactly

        UnloadExactly ->
            "Unload Exactly" ++ exactly

        FillTo ->
            "Fill Up to" ++ percent

        WaitFor ->
            "Wait for" ++ percent

        LoadDunnage ->
            if cargo == Fuel then
                "Load Optimal"

            else
                "Load Dunnage"

        SetAmountTo ->
            "Set Amount to" ++ exactly

        SetWaypointTo ->
            "Set Waypoint to" ++ exactly
