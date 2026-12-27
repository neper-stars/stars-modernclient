module OrdersTest exposing (suite)

{-| The expected texts follow PszGetDestName, PszGetETA and PszGetTaskName in report.c of the original.
-}

import Example
import Expect
import Json.Decode as Decode
import Orders
import Test exposing (Test, describe, test)
import Turn exposing (CargoKind(..), Fleet, GateTrouble(..), Task(..), TransportAction(..), Turn, Waypoint)


suite : Test
suite =
    describe "Orders"
        [ describe "describe"
            ([ ( Transport [ order Colonists UnloadAll 0 ], "Unload All" )
             , ( Transport [ order Ironium LoadAll 0, order Boranium LoadAll 0, order Germanium LoadAll 0, order Fuel LoadDunnage 0 ], "QuikLoad" )
             , ( Transport [ order Ironium UnloadAll 0, order Boranium UnloadAll 0, order Germanium UnloadAll 0, order Colonists UnloadAll 0, order Fuel LoadDunnage 0 ], "QuikDrop" )
             , ( Transport [ order Ironium WaitFor 100, order Boranium WaitFor 100, order Germanium WaitFor 100, order Fuel LoadDunnage 0 ], "WaitLoad" )
             , ( Transport [ order Fuel LoadDunnage 0 ], "Load Optimal" )
             , ( Transport [ order Ironium LoadAll 0, order Germanium FillTo 50 ], "Fill Up to 50%" )
             , ( Transport [ order Fuel SetAmountTo 200, order Ironium SetAmountTo 90 ], "Set Amount to 200mg" )
             , ( Transport [ order Boranium SetWaypointTo 90 ], "Set Waypoint to 90kT" )
             , ( Transport [], "Transport" )
             , ( LayMines (Just 3), "Lay Mine Field 3y" )
             , ( LayMines Nothing, "Lay Mine Field" )
             , ( Patrol { range = Just 150, warp = Nothing }, "Patrol 150ly" )
             ]
                |> List.map (\( task, expected ) -> test expected <| \() -> Orders.describe task |> Expect.equal expected)
            )
        , describe "destination, eta and task"
            [ shows "goes to the next waypoint" (Just Patrolling) flight [ "Status", "2y", "Colonize" ]
            , shows "waits for its cargo" (Just Waiting) flight [ "(Delayed)", "--", "Wait for 80%" ]
            , shows "stays to lay mines" (Just Laying) flight [ "(Delayed)", "--", "Lay Mine Field" ]
            , shows "stays to be scrapped" (Just Scrapped) flight [ "--", "--", "Scrap Fleet" ]
            , shows "shows its route order" (Just Routed) flight [ "Status", "2y", "Route" ]
            , shows "never arrives" Nothing { flight | years = Nothing } [ "Status", "Never", "Colonize" ]
            , shows "goes into deep space" Nothing { flight | name = "", task = Nothing } [ "Space (10, 20)", "2y", "--" ]
            , shows "uses a stargate" Nothing { flight | stargate = True, years = Just 1 } [ "Status", "1y", "Colonize" ]
            , shows "cannot use a stargate with its cargo" Nothing { flight | stargate = True, years = Nothing, gate = GateUnload } [ "Status", "Unload", "Colonize" ]
            , test "has no order" <|
                \() -> withFleet (\turn fleet -> report turn { fleet | route = [], orders = here Nothing fleet }) |> Expect.equal (Just [ "--", "--", "--" ])
            ]
        ]


type Here
    = Patrolling
    | Waiting
    | Laying
    | Scrapped
    | Routed


toTask : Here -> Task
toTask present =
    case present of
        Patrolling ->
            Patrol { range = Nothing, warp = Nothing }

        Waiting ->
            Transport [ order Ironium WaitFor 80 ]

        Laying ->
            LayMines Nothing

        Scrapped ->
            Scrap

        Routed ->
            Route


order : CargoKind -> TransportAction -> Int -> Turn.TransportOrder
order cargo action amount =
    { cargo = cargo, action = action, amount = amount }


flight : Waypoint
flight =
    { position = { x = 10, y = 20 }, name = "Status", to = { kind = Turn.ToPlanet, owner = 0, number = 1, position = { x = 10, y = 20 } }, warp = 7, stargate = False, years = Just 2, gate = Turn.GateFine, fuel = 0, task = Just Colonize }


shows : String -> Maybe Here -> Waypoint -> List String -> Test
shows name present waypoint expected =
    test name <|
        \() ->
            withFleet (\turn fleet -> report turn { fleet | route = [ waypoint ], orders = here (Maybe.map toTask present) fleet })
                |> Expect.equal (Just expected)


report : Turn -> Fleet -> List String
report turn fleet =
    [ Orders.destination turn fleet, Orders.eta turn fleet, Orders.task (\_ -> Nothing) turn fleet ]


here : Maybe Task -> Fleet -> Maybe Turn.Orders
here task fleet =
    fleet.orders |> Maybe.map (\orders -> { orders | here = task })


{-| With the first fleet of the player.
-}
withFleet : (Turn -> Fleet -> a) -> Maybe a
withFleet use =
    Decode.decodeString Turn.decoder Example.turn
        |> Result.toMaybe
        |> Maybe.andThen (\turn -> turn.fleets |> List.filter (.owner >> (==) turn.player) |> List.head |> Maybe.map (use turn))
