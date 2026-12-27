module CargoTest exposing (suite)

import Cargo exposing (Msg(..), State)
import Expect
import Json.Decode as Decode
import Json.Encode as Encode
import Order
import Test exposing (Test, describe, test)
import Turn exposing (Cargo, CargoKind(..), TargetKind(..))


amounts : Int -> Int -> Int -> Cargo
amounts ironium colonists fuel =
    { minerals = { ironium = ironium, boranium = 0, germanium = 0 }, colonists = colonists, fuel = fuel }


{-| A fleet with 20kT in a hold of 50kT, and 10mg of 100mg.
-}
state : { has : Cargo, room : Maybe { cargo : Int, fuel : Int }, takeable : Bool } -> State
state right =
    { fleet = 1
    , with = { kind = ToFleet, owner = 0, number = 2, position = { x = 1, y = 1 } }
    , left = { name = "Left", has = amounts 10 1000 10, room = Just { cargo = 50, fuel = 100 }, takeable = True }
    , right = { name = "Right", has = right.has, room = right.room, takeable = right.takeable }
    , kinds = []
    , load = amounts 0 0 0
    }


planet : State
planet =
    state { has = amounts 1000 500000 0, room = Nothing, takeable = True }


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
                state { has = amounts 5 0 95, room = Just { cargo = 8, fuel = 100 }, takeable = True }
                    |> (\with -> [ Cargo.limits Ironium with, Cargo.limits Fuel with ])
                    |> Expect.equal [ { least = -3, most = 5 }, { least = -5, most = 90 } ]
        , test "a fleet with too much can only give" <|
            \() ->
                let
                    left =
                        planet.left
                in
                { planet | left = { left | room = Just { cargo = 5, fuel = 100 } } } |> Cargo.limits Ironium |> Expect.equal { least = -10, most = 0 }
        , test "nobody takes the cargo of others" <|
            \() -> state { has = amounts 100 0 0, room = Nothing, takeable = False } |> Cargo.limits Ironium |> Expect.equal { least = -10, most = 0 }
        , test "a step too large goes to the limit" <|
            \() -> planet |> Cargo.update (Move Ironium 1000) |> Cargo.update (Move Colonists -3) |> .load |> Expect.equal (amounts 30 -300 0)
        , test "nothing to move, no order" <|
            \() -> planet |> Cargo.update (Move Ironium 5) |> Cargo.update (Move Ironium -5) |> Cargo.orders |> Expect.equal []
        , test "the order is saved and read again" <|
            \() ->
                let
                    orders =
                        planet |> Cargo.update (Set Colonists -4) |> Cargo.orders
                in
                List.map (Order.encode >> Encode.encode 0 >> Decode.decodeString Order.decoder) orders
                    |> Expect.equal [ Ok (Order.TransferCargo { fleet = 1, with = planet.with, load = amounts 0 -400 0 }) ]
        ]
