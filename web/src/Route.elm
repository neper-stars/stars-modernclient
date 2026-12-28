module Route exposing (Edit(..), Outcome, edit, orderOf, stops, targetOf)

{-| What the player does with the waypoints of a fleet, as FAddWayPoint, FHandleWayPointDrag and DeleteCurWayPoint in
scan.c of the original. A waypoint has a number: 0 is where the fleet is.
-}

import Map.Object as Object exposing (Object)
import Order exposing (Leg, RouteOrder)
import Turn exposing (Fleet, Point, Target, TargetKind(..), Task(..), Turn)


{-| A new waypoint comes after the selected one. In a hurry, the fleet goes as fast as its fuel allows. After a waypoint is
deleted, the previous one can be selected instead of the next one. `ChangeTask` is for a part of the task: the player can
change another part before the screen shows this one.
-}
type Edit
    = Add { to : Target, hurry : Bool }
    | Move Int Target
    | Delete { previous : Bool }
    | SetWarp { warp : Int, stargate : Bool }
    | StepWarp Int
    | SetTask (Maybe Task)
    | ChangeTask (Task -> Task)
    | SetRepeat Bool


{-| `plot` is the leg whose warp the engine has to choose, and `waypoint` the one to select.
-}
type alias Outcome =
    { route : RouteOrder
    , plot : Maybe { leg : Int, hurry : Bool }
    , waypoint : Int
    }


{-| The order for what the fleet already does.
-}
orderOf : Fleet -> RouteOrder
orderOf fleet =
    { fleet = fleet.number
    , here = fleet.orders |> Maybe.andThen .here
    , legs = List.map (\{ to, warp, stargate, task } -> { to = to, warp = warp, stargate = stargate, task = task }) fleet.route
    , repeat = fleet.orders |> Maybe.map .repeat |> Maybe.withDefault False
    }


{-| The places of the waypoints, the first one is where the fleet is.
-}
stops : Fleet -> List Point
stops fleet =
    fleet.position :: List.map .position fleet.route


targetOf : Object -> Target
targetOf object =
    let
        position =
            Object.position object
    in
    case object of
        Object.Planet { id } ->
            let
                (Turn.PlanetId number) =
                    id
            in
            { kind = ToPlanet, owner = 0, number = number, position = position }

        Object.Fleet { owner, number } ->
            { kind = ToFleet, owner = owner, number = number, position = position }

        Object.Minefield { owner, number } ->
            { kind = ToMinefield, owner = owner, number = number, position = position }

        Object.Packet { owner, number } ->
            { kind = ToPacket, owner = owner, number = number, position = position }

        Object.Salvage { owner, number } ->
            { kind = ToSalvage, owner = owner, number = number, position = position }

        Object.Wormhole { owner, number } ->
            { kind = ToWormhole, owner = owner, number = number, position = position }

        Object.Trader { owner, number } ->
            { kind = ToTrader, owner = owner, number = number, position = position }


{-| Nothing when there is nothing to do.
-}
edit : Turn -> Int -> Edit -> Fleet -> Maybe Outcome
edit turn waypoint change fleet =
    let
        route =
            orderOf fleet

        placeOf number =
            stops fleet |> List.drop number |> List.head |> filterNumber number

        done new =
            Just { route = new, plot = Nothing, waypoint = waypoint }

        withLeg new =
            if waypoint < 1 || waypoint > List.length route.legs then
                Nothing

            else
                done { route | legs = replace (waypoint - 1) new route.legs }
    in
    case change of
        Add { to, hurry } ->
            if List.member (Just to.position) [ placeOf waypoint, placeOf (waypoint + 1) ] then
                Nothing

            else
                Just (add waypoint to hurry route)

        Move number to ->
            if number < 1 || number > List.length route.legs then
                Nothing

            else if placeOf number == Just to.position then
                done { route | legs = replace (number - 1) (\leg -> { leg | to = to }) route.legs }

            else if List.member (Just to.position) [ placeOf (number - 1), placeOf (number + 1) ] then
                Just (delete { previous = True } number fleet.position route)

            else
                Just
                    { route = { route | legs = replace (number - 1) (\leg -> { leg | to = to }) route.legs }
                    , plot = Just { leg = number - 1, hurry = False }
                    , waypoint = number
                    }

        Delete next ->
            if waypoint < 1 || waypoint > List.length route.legs then
                Nothing

            else
                Just (delete next waypoint fleet.position route)

        SetWarp { warp, stargate } ->
            withLeg (\leg -> { leg | warp = warp, stargate = stargate })

        -- Of the next leg when no waypoint is selected. The stargate comes after warp 10, as in the gauge
        StepWarp by ->
            let
                step leg =
                    let
                        warp =
                            clamp 0 11 (by + warpOf leg)
                    in
                    { leg
                        | stargate = warp == 11
                        , warp =
                            if warp == 11 then
                                0

                            else
                                warp
                    }

                warpOf leg =
                    if leg.stargate then
                        11

                    else
                        leg.warp

                legs =
                    replace (max 0 (waypoint - 1)) step route.legs
            in
            if legs == route.legs then
                Nothing

            else
                done { route | legs = legs }

        SetTask task ->
            if waypoint == 0 then
                done { route | here = task }

            else
                withLeg (\leg -> { leg | task = task, to = mergeTarget turn fleet task leg.to })

        ChangeTask new ->
            if waypoint == 0 then
                route.here |> Maybe.andThen (\task -> done { route | here = Just (new task) })

            else
                withLeg (\leg -> { leg | task = Maybe.map new leg.task })

        SetRepeat repeat ->
            done { route | repeat = repeat }


filterNumber : Int -> Maybe a -> Maybe a
filterNumber number value =
    if number < 0 then
        Nothing

    else
        value


replace : Int -> (a -> a) -> List a -> List a
replace index change =
    List.indexedMap
        (\i item ->
            if i == index then
                change item

            else
                item
        )


{-| The task is the one of the waypoint before it, except that mines are laid until another order at the last one only.
-}
add : Int -> Target -> Bool -> RouteOrder -> Outcome
add after to hurry route =
    let
        before =
            route.legs |> List.drop (after - 1) |> List.head |> filterNumber (after - 1)

        task =
            case before of
                Just leg ->
                    leg.task

                Nothing ->
                    route.here

        left former =
            if former == Just (LayMines Nothing) then
                Nothing

            else
                former

        leg_ : Leg
        leg_ =
            { to = to
            , warp = before |> Maybe.map .warp |> Maybe.withDefault 0
            , stargate = before |> Maybe.map .stargate |> Maybe.withDefault False
            , task = task
            }

        legs =
            replace (after - 1) (\leg -> { leg | task = left leg.task }) route.legs
    in
    { route =
        { route
            | here =
                if after == 0 then
                    left route.here

                else
                    route.here
            , legs = List.take after legs ++ (leg_ :: List.drop after legs)
        }
    , plot = Just { leg = after, hurry = hurry }
    , waypoint = after + 1
    }


{-| Two waypoints at the same place after that become one.
-}
delete : { previous : Bool } -> Int -> Point -> RouteOrder -> Outcome
delete { previous } number start route =
    let
        before =
            List.take (number - 1) route.legs

        place =
            before |> List.reverse |> List.head |> Maybe.map (.to >> .position) |> Maybe.withDefault start

        after =
            case List.drop number route.legs of
                next :: rest ->
                    if next.to.position == place then
                        rest

                    else
                        next :: rest

                [] ->
                    []

        legs =
            before ++ after
    in
    { route = { route | legs = legs }
    , plot = Nothing
    , waypoint =
        if previous then
            number - 1

        else
            min number (List.length legs)
    }


{-| To merge with a fleet, the target must be one: the best is one of the same kind of ships, that goes nowhere.
-}
mergeTarget : Turn -> Fleet -> Maybe Task -> Target -> Target
mergeTarget turn fleet task target =
    let
        rank other =
            ( if List.any (\{ design } -> design == fleet.primary) other.composition then
                0

              else
                1
            , if List.isEmpty other.route then
                0

              else
                1
            )
    in
    if task /= Just Merge || target.kind == ToFleet then
        target

    else
        turn.fleets
            |> List.filter (\other -> other.owner == fleet.owner && other.number /= fleet.number && other.position == target.position)
            |> List.sortBy rank
            |> List.head
            |> Maybe.map (Object.Fleet >> targetOf)
            |> Maybe.withDefault target
