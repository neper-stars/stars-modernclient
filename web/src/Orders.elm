module Orders exposing (actionName, cargoName, describe, destination, eta, quikDrop, quikLoad, task, timeTo, transportOrder, waitLoad, warpFactor, years)

{-| What a fleet of the player will do next, in the words of the original: PszGetDestName, PszGetETA and
PszGetTaskName of report.c.
-}

import Format
import Turn exposing (CargoKind(..), Fleet, GateTrouble(..), Task(..), TransportAction(..), TransportOrder, Turn, Waypoint)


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


travelTime : Waypoint -> String
travelTime waypoint =
    waypoint.years |> Maybe.map (\time -> String.fromInt time ++ "y") |> Maybe.withDefault "Never"


{-| From where the fleet is to its nth waypoint, or the first reason why it may never be there.
-}
timeTo : Int -> Fleet -> String
timeTo count fleet =
    let
        legs =
            List.take count fleet.route
    in
    case ( List.filter (\leg -> leg.years == Nothing) legs, legs |> List.filterMap .years |> List.sum ) of
        ( leg :: _, _ ) ->
            case leg.gate of
                GateDanger ->
                    "Danger"

                GateUnload ->
                    "Unload"

                GateUncertain ->
                    "Uncertain"

                _ ->
                    "Never"

        ( [], 1 ) ->
            "1 year"

        ( [], total ) ->
            String.fromInt total ++ " years"


warpFactor : { a | warp : Int, stargate : Bool } -> String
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


{-| The task where the fleet is when it stays for it, else the one of the next waypoint. `zipName` is the name that the
player gives to some transport orders.
-}
task : (List TransportOrder -> Maybe String) -> Turn -> Fleet -> String
task zipName turn fleet =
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
    case shown of
        Just (Transport list) ->
            zipName list |> Maybe.withDefault (transport list)

        Just other ->
            describe other

        Nothing ->
            none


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

        Patrol { range } ->
            range |> Maybe.map (\distance -> "Patrol " ++ String.fromInt distance ++ "ly") |> Maybe.withDefault "Patrol"

        Route ->
            "Route"

        Transfer _ ->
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


{-| The zip orders of the original.
-}
quikLoad : List TransportOrder
quikLoad =
    zip [ Ironium, Boranium, Germanium ] LoadAll 0


quikDrop : List TransportOrder
quikDrop =
    zip [ Ironium, Boranium, Germanium, Colonists ] UnloadAll 0


waitLoad : List TransportOrder
waitLoad =
    zip [ Ironium, Boranium, Germanium ] WaitFor 100


zip : List CargoKind -> TransportAction -> Int -> List TransportOrder
zip cargoes action amount =
    List.map (\cargo -> { cargo = cargo, action = action, amount = amount }) cargoes ++ [ { cargo = Fuel, action = LoadDunnage, amount = 0 } ]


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
    actionName cargo action
        ++ (if List.member action [ LoadAll, UnloadAll, LoadDunnage ] then
                ""

            else if List.member action [ FillTo, WaitFor ] then
                percent

            else
                exactly
           )


cargoName : CargoKind -> String
cargoName cargo =
    case cargo of
        Ironium ->
            "Ironium"

        Boranium ->
            "Boranium"

        Germanium ->
            "Germanium"

        Colonists ->
            "Colonists"

        Fuel ->
            "Fuel"


actionName : CargoKind -> TransportAction -> String
actionName cargo action =
    case action of
        LoadAll ->
            "Load All Available"

        UnloadAll ->
            "Unload All"

        LoadExactly ->
            "Load Exactly"

        UnloadExactly ->
            "Unload Exactly"

        FillTo ->
            "Fill Up to"

        WaitFor ->
            "Wait for"

        LoadDunnage ->
            if cargo == Fuel then
                "Load Optimal"

            else
                "Load Dunnage"

        SetAmountTo ->
            "Set Amount to"

        SetWaypointTo ->
            "Set Waypoint to"
