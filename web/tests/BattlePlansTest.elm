module BattlePlansTest exposing (suite)

import BattlePlans exposing (Change(..), Msg(..), Step(..))
import Example
import Expect
import Json.Decode as Decode
import Order exposing (Order(..))
import Test exposing (Test, describe, test)
import Turn exposing (Prey(..), Turn)


{-| Nothing if the turn cannot be read.
-}
withTurn : (Turn -> Expect.Expectation) -> () -> Expect.Expectation
withTurn check () =
    case Decode.decodeString Turn.decoder Example.turn of
        Ok turn ->
            check turn

        Err error ->
            Expect.fail (Decode.errorToString error)


names : List Order -> List ( Int, String )
names =
    List.filterMap
        (\order ->
            case order of
                ChangeBattlePlan { id, strategy } ->
                    Just ( id, strategy.name )

                _ ->
                    Nothing
        )


suite : Test
suite =
    describe "Battle plans"
        [ test "a copy has the first free ID and another name, that the player can change" <|
            withTurn
                (\turn ->
                    let
                        without =
                            { turn | battlePlans = List.filter (.id >> (/=) 2) turn.battlePlans }
                    in
                    BattlePlans.update without Copy (BattlePlans.init 1)
                        |> Tuple.mapSecond names
                        |> Expect.equal ( { plan = 2, fleet = Nothing, step = Naming "Kill Starbase (2)" }, [ ( 2, "Kill Starbase (2)" ) ] )
                )
        , test "a name without change orders nothing" <|
            withTurn
                (\turn ->
                    [ "Sniper ", "Hunter" ]
                        |> List.map (\name -> BattlePlans.update turn AcceptName { plan = 3, fleet = Nothing, step = Naming name } |> Tuple.second |> names)
                        |> Expect.equal [ [], [ ( 3, "Hunter" ) ] ]
                )
        , test "a change keeps those that the screen does not show yet" <|
            withTurn
                (\turn ->
                    let
                        change one from =
                            BattlePlans.update from (Change one) (BattlePlans.init 3)
                                |> Tuple.second
                                |> List.filterMap
                                    (\order ->
                                        case order of
                                            ChangeBattlePlan { strategy } ->
                                                Just strategy

                                            _ ->
                                                Nothing
                                    )

                        ordered strategies =
                            { turn
                                | battlePlans =
                                    List.map
                                        (\plan ->
                                            if plan.id == 3 then
                                                { plan | strategy = List.head strategies |> Maybe.withDefault plan.strategy }

                                            else
                                                plan
                                        )
                                        turn.battlePlans
                            }
                    in
                    ordered (change (Primary Freighters) turn)
                        |> change (DumpCargo True)
                        |> List.map (\{ primary, dumpCargo } -> ( primary, dumpCargo ))
                        |> Expect.equal [ ( Freighters, True ) ]
                )
        , test "the fleet that opened the dialog gets its plan at the end" <|
            withTurn
                (\turn ->
                    case List.filter (\{ owner, orders } -> owner == turn.player && orders /= Nothing) turn.fleets of
                        { number, orders } :: _ ->
                            let
                                close state plan =
                                    BattlePlans.update turn (Choose plan) state |> Tuple.first |> BattlePlans.update turn Close |> Tuple.second

                                present =
                                    orders |> Maybe.map .battlePlan |> Maybe.withDefault 0

                                other =
                                    modBy 5 (present + 1)

                                opened =
                                    BattlePlans.forFleet { fleet = number, plan = present }
                            in
                            [ close opened other, close opened present, close (BattlePlans.init present) other ]
                                |> Expect.equal [ [ UseBattlePlan { fleet = number, plan = other } ], [], [] ]

                        [] ->
                            Expect.fail "no fleet"
                )
        , test "only the deletion of a plan that fleets use needs an answer" <|
            withTurn
                (\turn ->
                    let
                        using =
                            { turn | fleets = List.map (\fleet -> { fleet | orders = Maybe.map (\orders -> { orders | battlePlan = 4 }) fleet.orders }) turn.fleets }
                    in
                    Expect.all
                        [ \_ -> BattlePlans.update turn Delete (BattlePlans.init 4) |> Expect.equal ( BattlePlans.init 3, [ DeleteBattlePlan 4 ] )
                        , \_ -> BattlePlans.update using Delete (BattlePlans.init 4) |> Expect.equal ( { plan = 4, fleet = Nothing, step = Deleting }, [] )
                        , \_ -> BattlePlans.update using ConfirmDelete { plan = 4, fleet = Nothing, step = Deleting } |> Expect.equal ( BattlePlans.init 3, [ DeleteBattlePlan 4 ] )
                        ]
                        ()
                )
        ]
