module WarningsTest exposing (suite)

import Example
import Expect
import Json.Decode as Decode
import Test exposing (Test, describe, test)
import Turn exposing (CargoKind(..), Fleet, GateTrouble(..), PlanetId(..), Product(..), TargetKind(..), Task(..), TransportAction(..), Turn, Waypoint)
import Warnings


{-| Only the first fleet of the player, without any cargo and with 100mg of fuel, and only its warnings.
-}
fleet : String -> (Fleet -> Fleet) -> List String -> Test
fleet name change expected =
    test name <|
        \() ->
            case Decode.decodeString Turn.decoder Example.turn of
                Ok turn ->
                    turn.fleets
                        |> List.filter (.owner >> (==) turn.player)
                        |> List.take 1
                        |> List.map
                            (\one ->
                                change
                                    { one
                                        | cargo = Just { minerals = { ironium = 0, boranium = 0, germanium = 0 }, colonists = 0, fuel = 100 }
                                        , orders = Maybe.map (\orders -> { orders | here = Nothing }) one.orders
                                    }
                            )
                        |> (\fleets -> Warnings.all { turn | fleets = fleets, planets = [], designs = List.map (\design -> { design | colonizes = True }) turn.designs })
                        |> List.concatMap Tuple.second
                        |> Expect.equal expected

                Err error ->
                    Expect.fail (Decode.errorToString error)


to : String -> Maybe Task -> Waypoint
to name task =
    { position = { x = 1, y = 2 }
    , name = name
    , to = { kind = ToPlanet, owner = 0, number = 1, position = { x = 1, y = 2 } }
    , warp = 6
    , stargate = False
    , years = Just 1
    , gate = GateFine
    , fuel = 50
    , task = task
    }


{-| The planets that send and receive packets are the first two of the player.
-}
packets : String -> { warp : Int, driver : Int, drivers : Bool, sends : Bool } -> List String -> Test
packets name { warp, driver, drivers, sends } expected =
    test name <|
        \() ->
            case Decode.decodeString Turn.decoder Example.turn |> Result.map (\turn -> ( turn, List.filter (.economy >> (/=) Nothing) turn.planets )) of
                Ok ( turn, sender :: receiver :: _ ) ->
                    let
                        starbase =
                            turn.planets |> List.filterMap (.economy >> Maybe.andThen .starbase) |> List.head

                        line =
                            { product = Structure "mixedPacket", auto = True, count = 1, name = "", cost = { minerals = { ironium = 0, boranium = 0, germanium = 0 }, resources = 0 }, percent = 0, first = 1, last = 1 }

                        sending economy =
                            { economy
                                | packets = Just { planet = receiver.id, warp = warp }
                                , queue =
                                    if sends then
                                        [ line ]

                                    else
                                        []
                            }

                        receiving economy =
                            { economy | packets = Nothing, starbase = Maybe.map (\base -> { base | driver = driver, drivers = drivers }) starbase }
                    in
                    Warnings.all
                        { turn
                            | fleets = []
                            , planets = [ { sender | economy = Maybe.map sending sender.economy }, { receiver | name = "There", economy = Maybe.map receiving receiver.economy } ]
                        }
                        |> List.concatMap Tuple.second
                        |> Expect.equal expected

                Ok _ ->
                    Expect.fail "not enough planets"

                Err error ->
                    Expect.fail (Decode.errorToString error)


suite : Test
suite =
    describe "Warnings"
        [ fleet "nothing for a normal flight" (\one -> { one | route = [ to "A" Nothing, to "B" (Just Scrap) ] }) []
        , fleet "the next flight needs too much fuel, not the others"
            (\one ->
                let
                    far name =
                        to name Nothing |> (\waypoint -> { waypoint | fuel = 417 })
                in
                { one | route = [ far "A", far "B" ] }
            )
            [ "A: Est Fuel Usage 417mg, Fuel 100mg" ]
        , fleet "a stargate that damages the ships"
            (\one -> { one | route = [ to "A" Nothing |> (\waypoint -> { waypoint | stargate = True, warp = 0, years = Nothing, gate = GateDanger, fuel = 0 }) ] })
            [ "A: Use Stargate - Danger" ]
        , fleet "a colony ship needs colonists" (\one -> { one | route = [ to "A" (Just Colonize) ] }) [ "A: Remember to load colonists before embarking on the mission!" ]
        , fleet "but it can load them before"
            (\one -> { one | route = [ to "A" (Just (Transport [ { cargo = Colonists, action = LoadAll, amount = 0 } ])), to "B" (Just Colonize) ] })
            []
        , packets "packets need a mass driver" { warp = 7, driver = 0, drivers = False, sends = True } [ "There: Warning: The receiving planet must have a mass driver or it will take damage." ]
        , packets "a slower mass driver is not enough" { warp = 9, driver = 7, drivers = True, sends = True } [ "There: Warning: The receiving planet must have a mass driver at least as capable or it will take damage." ]
        , packets "two drivers catch one more warp" { warp = 8, driver = 7, drivers = True, sends = True } []
        , packets "without any packet, there is no danger" { warp = 9, driver = 0, drivers = False, sends = False } []
        ]
