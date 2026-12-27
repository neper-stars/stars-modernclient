module RouteTest exposing (suite)

import Example
import Expect exposing (Expectation)
import Json.Decode as Decode
import Json.Encode as Encode
import Order
import Route exposing (Edit(..))
import Test exposing (Test, describe, test)
import Turn exposing (CargoKind(..), Fleet, Target, TargetKind(..), Task(..), TransportAction(..), Turn)
import WaypointTask


{-| With the first fleet of the player, that goes to these places at warp 6.
-}
withFleet : List ( Target, Maybe Task ) -> (Turn -> Fleet -> Expectation) -> Expectation
withFleet legs check =
    case Decode.decodeString Turn.decoder Example.turn of
        Ok turn ->
            case List.filter (.owner >> (==) turn.player) turn.fleets of
                fleet :: _ ->
                    check turn
                        { fleet
                            | route = List.map waypoint legs
                            , orders = Maybe.map (\orders -> { orders | here = Nothing, repeat = False }) fleet.orders
                        }

                [] ->
                    Expect.fail "no fleet"

        Err error ->
            Expect.fail (Decode.errorToString error)


waypoint : ( Target, Maybe Task ) -> Turn.Waypoint
waypoint ( to, task ) =
    { position = to.position, name = "", to = to, warp = 6, stargate = False, years = Just 1, gate = Turn.GateFine, fuel = 0, task = task }


space : Int -> Target
space x =
    { kind = ToSpace, owner = 0, number = 0, position = { x = x, y = 1 } }


xs : Route.Outcome -> List Int
xs { route } =
    List.map (.to >> .position >> .x) route.legs


edits : String -> List ( Target, Maybe Task ) -> Int -> Edit -> (Maybe Route.Outcome -> Expectation) -> Test
edits name legs selected edit check =
    test name <| \() -> withFleet legs (\turn fleet -> Route.edit turn selected edit fleet |> check)


suite : Test
suite =
    describe "Route"
        [ describe "add"
            [ edits "after the selected waypoint, with its warp and its task"
                [ ( space 1, Just Colonize ), ( space 2, Nothing ) ]
                1
                (Add { to = space 9, hurry = True })
                (Expect.all
                    [ Maybe.map xs >> Expect.equal (Just [ 1, 9, 2 ])
                    , Maybe.map .waypoint >> Expect.equal (Just 2)
                    , Maybe.andThen .plot >> Expect.equal (Just { leg = 1, hurry = True })
                    , Maybe.andThen (.route >> .legs >> List.drop 1 >> List.head) >> Expect.equal (Just { to = space 9, warp = 6, stargate = False, task = Just Colonize })
                    ]
                )
            , edits "not where the selected waypoint is" [ ( space 1, Nothing ) ] 1 (Add { to = space 1, hurry = False }) (Expect.equal Nothing)
            , edits "not where the next waypoint is" [ ( space 1, Nothing ) ] 0 (Add { to = space 1, hurry = False }) (Expect.equal Nothing)
            , edits "mines without end are only laid at the last waypoint"
                [ ( space 1, Just (LayMines Nothing) ) ]
                1
                (Add { to = space 2, hurry = False })
                (Maybe.map (.route >> .legs >> List.map .task) >> Expect.equal (Just [ Nothing, Just (LayMines Nothing) ]))
            ]
        , describe "delete"
            [ edits "selects the next one"
                [ ( space 1, Nothing ), ( space 2, Nothing ), ( space 3, Nothing ) ]
                2
                (Delete { previous = False })
                (Maybe.map (\outcome -> ( xs outcome, outcome.waypoint )) >> Expect.equal (Just ( [ 1, 3 ], 2 )))
            , edits "or the previous one"
                [ ( space 1, Nothing ), ( space 2, Nothing ), ( space 3, Nothing ) ]
                2
                (Delete { previous = True })
                (Maybe.map (\outcome -> ( xs outcome, outcome.waypoint )) >> Expect.equal (Just ( [ 1, 3 ], 1 )))
            , edits "two waypoints of the same place become one"
                [ ( space 1, Nothing ), ( space 2, Nothing ), ( space 1, Nothing ), ( space 4, Nothing ) ]
                2
                (Delete { previous = False })
                (Maybe.map xs >> Expect.equal (Just [ 1, 4 ]))
            , edits "never where the fleet is" [ ( space 1, Nothing ) ] 0 (Delete { previous = True }) (Expect.equal Nothing)
            ]
        , describe "move"
            [ edits "needs another warp"
                [ ( space 1, Just Scrap ), ( space 2, Nothing ) ]
                0
                (Move 1 (space 8))
                (Maybe.map (\outcome -> ( xs outcome, outcome.plot, outcome.waypoint )) >> Expect.equal (Just ( [ 8, 2 ], Just { leg = 0, hurry = False }, 1 )))
            , edits "to the place of its neighbour deletes it" [ ( space 1, Nothing ), ( space 2, Nothing ) ] 1 (Move 1 (space 2)) (Maybe.map xs >> Expect.equal (Just [ 2 ]))
            , edits "to something else of the same place keeps the warp"
                [ ( space 1, Nothing ) ]
                1
                (Move 1 { kind = ToFleet, owner = 0, number = 4, position = { x = 1, y = 1 } })
                (Maybe.map (\{ plot, route } -> ( plot, List.map (.to >> .kind) route.legs )) >> Expect.equal (Just ( Nothing, [ ToFleet ] )))
            ]
        , test "a merge targets a fleet of the player" <|
            \() ->
                withFleet []
                    (\turn fleet ->
                        case List.filter (\other -> other.owner == turn.player && other.number /= fleet.number) turn.fleets of
                            other :: _ ->
                                let
                                    target =
                                        space 0
                                in
                                Route.edit turn 1 (SetTask (Just Merge)) { fleet | route = [ waypoint ( { target | position = other.position }, Nothing ) ] }
                                    |> Maybe.andThen (.route >> .legs >> List.head)
                                    |> Maybe.map (\leg -> ( leg.to.kind, leg.to.owner, leg.to.position ))
                                    |> Expect.equal (Just ( ToFleet, turn.player, other.position ))

                            [] ->
                                Expect.fail "only one fleet"
                    )
        , test "every kind of target and task is saved and read again" <|
            \() ->
                let
                    kinds =
                        [ ToSpace, ToPlanet, ToFleet, ToMinefield, ToPacket, ToSalvage, ToWormhole, ToTrader ]

                    transports =
                        List.map2 (\cargo action -> { cargo = cargo, action = action, amount = 7 })
                            [ Ironium, Boranium, Germanium, Colonists, Fuel, Fuel, Fuel, Fuel, Fuel ]
                            [ LoadAll, UnloadAll, LoadExactly, UnloadExactly, FillTo, WaitFor, LoadDunnage, SetAmountTo, SetWaypointTo ]

                    tasks =
                        [ Transport transports
                        , Colonize
                        , RemoteMine
                        , Merge
                        , Scrap
                        , LayMines (Just 3)
                        , LayMines Nothing
                        , Patrol { range = Just 50, warp = Just 4 }
                        , Patrol { range = Nothing, warp = Nothing }
                        , Turn.Route
                        , Transfer 2
                        ]

                    leg kind task =
                        { to = { kind = kind, owner = 1, number = 2, position = { x = 3, y = 4 } }, warp = 5, stargate = True, task = task }

                    order =
                        Order.ChangeRoute { fleet = 3, here = Just Colonize, legs = List.map (\kind -> leg kind Nothing) kinds ++ List.map (Just >> leg ToSpace) tasks, repeat = True }
                in
                Order.encode order |> Encode.encode 0 |> Decode.decodeString Order.decoder |> Expect.equal (Ok order)
        , describe "notes"
            [ notes "nothing without a task" Nothing []
            , notes "a merge needs a fleet" (Just Merge) [ True ]
            , notes "the scrap is not a problem" (Just Scrap) [ False ]
            , notes "only colony ships colonize" (Just Colonize) [ True ]
            , notes "mines need layers" (Just (LayMines Nothing)) [ True ]
            , notes "robots mine" (Just RemoteMine) [ True ]
            ]
        ]


notes : String -> Maybe Task -> List Bool -> Test
notes name task expected =
    test name <|
        \() ->
            withFleet []
                (\turn fleet ->
                    WaypointTask.notes turn { fleet | composition = [] } { position = { x = 0, y = 0 }, target = Just (space 0), task = task }
                        |> List.map .problem
                        |> Expect.equal expected
                )
