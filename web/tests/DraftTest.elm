module DraftTest exposing (suite)

import Draft exposing (Draft)
import Expect
import Json.Decode as Decode
import Json.Encode as Encode
import Order exposing (Order(..))
import Test exposing (Test, describe, test)
import Turn exposing (Foes(..), PlanetId(..), Prey(..), Product(..), Tactic(..))


research : Int -> Order
research percent =
    ChangeResearch { percent = percent, current = "energy", next = "lowest" }


queue : Int -> Order
queue planet =
    ChangeQueue (PlanetId planet)
        [ { product = ShipDesign 3, auto = False, count = 2 }
        , { product = StarbaseDesign 1, auto = False, count = 1 }
        , { product = Structure "factory", auto = True, count = 100 }
        ]


settings : Order
settings =
    ChangeSettings { planet = PlanetId 7, researchGetsLeftovers = True, route = Just (PlanetId 2), packets = Just { planet = PlanetId 3, warp = 9 } }


colonies : Order
colonies =
    ChangeColonies { researchGetsLeftovers = True, items = [ { product = Structure "mine", auto = True, count = 1020 } ] }


design : Int -> String -> Order
design number name =
    ChangeDesign { id = { starbase = False, number = number }, plan = { name = name, hull = "Scout", picture = 2, slots = [ { part = "Quick Jump 5", count = 1 }, { part = "", count = 0 } ] } }


battlePlan : Int -> String -> Order
battlePlan id name =
    ChangeBattlePlan { id = id, strategy = { name = name, primary = Freighters, secondary = AnyPrey, tactic = DisengageIfChallenged, attack = OnePlayer 2, dumpCargo = True } }


saved : Draft -> Result String Draft
saved draft =
    Draft.encode draft |> Encode.encode 0 |> Decode.decodeString Draft.decoder |> Result.mapError Decode.errorToString


suite : Test
suite =
    describe "Orders of the year"
        [ test "the last one for the same subject is enough" <|
            \() ->
                Draft.empty
                    |> Draft.give [ research 10 ]
                    |> Draft.give [ queue 7 ]
                    |> Draft.give [ queue 8 ]
                    |> Draft.give [ research 20 ]
                    |> Draft.orders
                    |> Expect.equal [ queue 7, queue 8, research 20 ]
        , test "a queue keeps the design that it was given with" <|
            \() ->
                Draft.empty
                    |> Draft.give [ design 6 "Eye" ]
                    |> Draft.give [ queue 7 ]
                    |> Draft.give [ design 6 "Ear", DeleteDesign { starbase = True, number = 1 } ]
                    |> (\draft -> ( Draft.orders draft, saved draft |> Result.map Draft.orders ))
                    |> (\( given, read ) ->
                            Expect.all
                                [ \_ -> Expect.equal [ design 6 "Eye", queue 7, design 6 "Ear", DeleteDesign { starbase = True, number = 1 } ] given
                                , \_ -> Expect.equal (Ok given) read
                                ]
                                ()
                       )
        , test "a changed battle plan stays before the fleets that use it, but not before a deletion" <|
            \() ->
                let
                    use plan =
                        UseBattlePlan { fleet = 3, plan = plan }
                in
                Draft.empty
                    |> Draft.give [ battlePlan 5 "Raid", use 5, battlePlan 5 "Hide", use 4, use 5 ]
                    |> Draft.give [ DeleteBattlePlan 5, battlePlan 5 "New", battlePlan 5 "Newer" ]
                    |> (\draft -> ( Draft.orders draft, saved draft |> Result.map Draft.orders ))
                    |> (\( given, read ) ->
                            Expect.all
                                [ \_ -> Expect.equal [ battlePlan 5 "Hide", use 5, DeleteBattlePlan 5, battlePlan 5 "Newer" ] given
                                , \_ -> Expect.equal (Ok given) read
                                ]
                                ()
                       )
        , test "a minefield detonates or not, each on its own" <|
            \() ->
                let
                    detonate minefield detonating =
                        Detonate { minefield = minefield, detonating = detonating }
                in
                Draft.empty
                    |> Draft.give [ detonate 0 True, detonate 1 True, detonate 0 False ]
                    |> (\draft -> ( Draft.orders draft, saved draft |> Result.map Draft.orders ))
                    |> Expect.equal ( [ detonate 1 True, detonate 0 False ], Ok [ detonate 1 True, detonate 0 False ] )
        , test "a message without text takes the older one back" <|
            \() ->
                let
                    letter id words =
                        SendMessage { id = id, to = Just 1, reply = Just 0, text = words }
                in
                Draft.empty
                    |> Draft.give [ letter 1 "Hello", letter 2 "Peace?", DeleteBattlePlan 3 ]
                    |> Draft.give [ letter 1 "Hello\n!" ]
                    |> Draft.give [ letter 2 "" ]
                    |> (\draft -> ( Draft.orders draft, saved draft |> Result.map Draft.orders, Draft.letters (Draft.undo draft) |> List.map .text ))
                    |> Expect.equal ( [ DeleteBattlePlan 3, letter 1 "Hello\n!" ], Ok [ DeleteBattlePlan 3, letter 1 "Hello\n!" ], [ "Hello\n!", "Peace?" ] )
        , test "undo gives back the replaced order, and orders given together go together" <|
            \() ->
                let
                    draft =
                        Draft.empty |> Draft.give [ research 10 ] |> Draft.give [ research 20 ] |> Draft.give [ settings, queue 7 ]
                in
                [ draft, Draft.undo draft, Draft.undo (Draft.undo draft), Draft.undo (Draft.undo (Draft.undo draft)) ]
                    |> List.map (\one -> ( Draft.orders one, Draft.canUndo one ))
                    |> Expect.equal
                        [ ( [ research 20, settings, queue 7 ], True )
                        , ( [ research 20 ], True )
                        , ( [ research 10 ], True )
                        , ( [], False )
                        ]
        , test "every kind of order is saved, and can be undone after that" <|
            \() ->
                let
                    list =
                        [ research 10, colonies, settings, queue 7 ]
                in
                saved (Draft.give list Draft.empty)
                    |> Result.map (\draft -> ( Draft.orders draft, Draft.orders (Draft.undo draft) ))
                    |> Expect.equal (Ok ( list, List.take 3 list ))
        , test "nothing changes after the submission" <|
            \() ->
                saved (Draft.empty |> Draft.give [ research 10 ] |> Draft.submit)
                    |> Result.map (Draft.give [ queue 7 ] >> Draft.undo >> (\draft -> ( Draft.orders draft, Draft.canUndo draft, Draft.submitted draft )))
                    |> Expect.equal (Ok ( [ research 10 ], False, True ))
        , test "a draft of another version is refused" <|
            \() ->
                Decode.decodeString Draft.decoder """{"schema":1,"orders":[],"submitted":false}""" |> Expect.err
        , test "the orders of the client 0.2.0 can still be read" <|
            \() ->
                Decode.decodeString Draft.decoder """{"schema":29,"orders":[],"submitted":false}""" |> Expect.ok
        ]
