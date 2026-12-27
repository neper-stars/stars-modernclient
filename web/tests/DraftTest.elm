module DraftTest exposing (suite)

import Draft exposing (Draft)
import Expect
import Json.Decode as Decode
import Json.Encode as Encode
import Order exposing (Order(..))
import Test exposing (Test, describe, test)
import Turn exposing (PlanetId(..), Product(..))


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
        ]
