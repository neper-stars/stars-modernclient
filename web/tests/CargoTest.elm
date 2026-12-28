module CargoTest exposing (suite)

import Cargo exposing (Giver(..), Msg(..), State)
import Example
import Expect
import Json.Decode as Decode
import Json.Encode as Encode
import Map.Object as Object
import Order
import Test exposing (Test, describe, test)
import Turn exposing (Cargo, CargoKind(..), TargetKind(..))


amounts : Int -> Int -> Int -> Cargo
amounts ironium colonists fuel =
    { minerals = { ironium = ironium, boranium = 0, germanium = 0 }, colonists = colonists, fuel = fuel }


{-| A fleet with 20kT in a hold of 50kT, and 10mg of 100mg.
-}
state : { has : Cargo, room : Maybe { cargo : Int, fuel : Int } } -> State
state right =
    { from = FleetGives 1
    , with = { kind = ToFleet, owner = 0, number = 2, position = { x = 1, y = 1 } }
    , left = { name = "Left", has = amounts 10 1000 10, room = Just { cargo = 50, fuel = 100 } }
    , right = { name = "Right", has = right.has, room = right.room }
    , kinds = []
    , load = amounts 0 0 0
    }


planet : State
planet =
    state { has = amounts 1000 500000 0, room = Nothing }


suite : Test
suite =
    describe "Cargo"
        [ test "the hold limits what the fleet takes, and its cargo what it gives" <|
            \() -> Cargo.limits Ironium planet |> Expect.equal { least = -10, most = 30 }
        , test "all the cargoes share the hold" <|
            \() -> planet |> Cargo.update (Set Colonists 25) |> Cargo.limits Ironium |> Expect.equal { least = -10, most = 5 }
        , test "what it gives makes room" <|
            \() -> planet |> Cargo.update (Set Ironium -10) |> Cargo.limits Colonists |> Expect.equal { least = -10, most = 40 }
        , test "the hold of the other fleet has a limit too" <|
            \() ->
                state { has = amounts 5 0 95, room = Just { cargo = 8, fuel = 100 } }
                    |> (\with -> [ Cargo.limits Ironium with, Cargo.limits Fuel with ])
                    |> Expect.equal [ { least = -3, most = 5 }, { least = -5, most = 90 } ]
        , test "a fleet with too much can only give" <|
            \() ->
                let
                    left =
                        planet.left
                in
                { planet | left = { left | room = Just { cargo = 5, fuel = 100 } } } |> Cargo.limits Ironium |> Expect.equal { least = -10, most = 0 }
        , test "with the fleets of others: gives anything, and only takes what the player sees" <|
            \() ->
                withOther (Just (amounts 4 0 0))
                    |> List.map (Maybe.map (\with -> ( with.kinds, Cargo.limits Ironium with, Cargo.limits Fuel with )))
                    |> Expect.equal
                        [ Just ( [ Fuel, Ironium, Boranium, Germanium ], { least = -10, most = 4 }, { least = -10, most = 0 } ) ]
        , test "nothing to take when the player does not see the cargo" <|
            \() -> withOther Nothing |> List.map (Maybe.map (Cargo.limits Ironium)) |> Expect.equal [ Just { least = -10, most = 0 } ]
        , test "a step too large goes to the limit" <|
            \() -> planet |> Cargo.update (Set Ironium 1000) |> Cargo.update (Set Colonists -3) |> .load |> Expect.equal (amounts 30 -300 0)
        , test "nothing to move, no order" <|
            \() -> planet |> Cargo.update (Set Ironium 5) |> Cargo.update (Set Ironium 0) |> Cargo.orders |> Expect.equal []
        , test "the order is saved and read again" <|
            \() ->
                let
                    orders =
                        planet |> Cargo.update (Set Colonists -4) |> Cargo.orders
                in
                List.map (Order.encode >> Encode.encode 0 >> Decode.decodeString Order.decoder) orders
                    |> Expect.equal [ Ok (Order.TransferCargo { fleet = 1, with = planet.with, load = amounts 0 -400 0 }) ]
        , test "in deep space: throws anything away, and takes back what is there but not the fuel" <|
            \() ->
                inSpace (\_ turn -> turn) Cargo.jettison
                    |> Expect.equal [ Just ( "Deep Space", [ { least = -10, most = 0 }, { least = -10, most = 4 } ] ) ]
        , test "no jettison where there is a salvage" <|
            \() -> inSpace (\place turn -> { turn | salvages = [ salvage place ] }) Cargo.jettison |> Expect.equal [ Nothing ]
        , test "a salvage gives its minerals, and has little room" <|
            \() ->
                inSpace (\_ turn -> turn) (\turn fleet -> Cargo.init turn fleet (Object.Salvage (salvage fleet.position)))
                    |> Expect.equal [ Just ( "Salvage", [ { least = 0, most = 0 }, { least = -5, most = 15 } ] ) ]
        , test "a planet only gives minerals, to the fleets of others" <|
            \() ->
                case Decode.decodeString Turn.decoder Example.turn of
                    Ok turn ->
                        let
                            homes =
                                List.filter (\one -> one.owner == Just turn.player) turn.planets

                            gifts =
                                List.concatMap
                                    (\home ->
                                        turn.fleets
                                            |> List.take 1
                                            |> List.filterMap (\fleet -> Cargo.ofPlanet turn home { fleet | owner = turn.player + 1, position = home.position })
                                    )
                                    homes
                                    |> List.take 1

                            stock =
                                homes |> List.filterMap .surface |> List.map .ironium |> List.take 1
                        in
                        Expect.all
                            [ \_ -> List.map (Cargo.limits Ironium) gifts |> Expect.equal (List.map (\ironium -> { least = -ironium, most = 0 }) stock)
                            , \_ ->
                                List.concatMap (Cargo.update (Set Ironium -3) >> Cargo.orders) gifts
                                    |> List.map (Order.encode >> Encode.encode 0 >> Decode.decodeString Order.decoder)
                                    |> Expect.equal
                                        (List.map2 (\home with -> Ok (Order.GiveMinerals { planet = home.id, to = with, minerals = { ironium = 3, boranium = 0, germanium = 0 } }))
                                            homes
                                            (List.map .with gifts)
                                        )
                            , \_ -> List.length gifts |> Expect.equal 1
                            ]
                            ()

                    Err error ->
                        Expect.fail (Decode.errorToString error)
        ]


{-| A fleet of the example that has 10kT and 10mg, and one of another player.
-}
withOther : Maybe Cargo -> List (Maybe State)
withOther cargo =
    case Decode.decodeString Turn.decoder Example.turn of
        Ok turn ->
            turn.fleets
                |> List.filter (\fleet -> fleet.owner == turn.player && (fleet.orders |> Maybe.map (.cargoCapacity >> (<) 20) |> Maybe.withDefault False))
                |> List.take 1
                |> List.map (\fleet -> Cargo.init turn { fleet | cargo = Just (amounts 10 0 10) } (Object.Fleet { fleet | owner = turn.player + 1, cargo = cargo, orders = Nothing }))

        Err _ ->
            []


salvage : Turn.Point -> Turn.Salvage
salvage place =
    { position = place, owner = 1, number = 3, minerals = { ironium = 15, boranium = 0, germanium = 0 }, capacity = 20 }


{-| The name of the other side and the limits of the fuel and of the ironium, for a fleet that has 10kT and 10mg where 4kT
and 5mg were thrown away.
-}
inSpace : (Turn.Point -> Turn.Turn -> Turn.Turn) -> (Turn.Turn -> Turn.Fleet -> Maybe State) -> List (Maybe ( String, List { least : Int, most : Int } ))
inSpace with open =
    case Decode.decodeString Turn.decoder Example.turn of
        Ok turn ->
            let
                place =
                    { x = 1, y = 1 }
            in
            turn.fleets
                |> List.filter (\fleet -> fleet.owner == turn.player && (fleet.orders |> Maybe.map (.cargoCapacity >> (<) 30) |> Maybe.withDefault False))
                |> List.take 1
                |> List.map (\fleet -> open (with place { turn | jettisoned = [ { position = place, cargo = amounts 4 0 5 } ] }) { fleet | position = place, cargo = Just (amounts 10 0 10) })
                |> List.map (Maybe.map (\one -> ( one.right.name, [ Cargo.limits Fuel one, Cargo.limits Ironium one ] )))

        Err _ ->
            []
