module DesignerTest exposing (suite)

import Designer exposing (Msg(..), Over(..), Shown(..), State)
import Example
import Expect
import Json.Decode as Decode
import Test exposing (Test, describe, test)
import Turn exposing (Turn)


{-| Nothing if the turn cannot be read.
-}
withTurn : (Turn -> Expect.Expectation) -> () -> Expect.Expectation
withTurn check () =
    case Decode.decodeString Turn.decoder Example.turn of
        Ok turn ->
            check turn

        Err error ->
            Expect.fail (Decode.errorToString error)


after : Turn -> List Msg -> State
after turn =
    List.foldl (Designer.update turn) Designer.init


plan : State -> ( String, List ( String, Int ) )
plan { editing } =
    editing
        |> Maybe.map (\one -> ( one.plan.name, List.map (\{ part, count } -> ( part, count )) one.plan.slots ))
        |> Maybe.withDefault ( "", [] )


click : Int -> Msg
click index =
    ClickSlot index { shift = False, ctrl = False }


drag : { part : String, from : Maybe Int, count : Int } -> Over -> List Msg
drag what to =
    [ Press what ( 0, 0 ), Move { pressed = True } to ( 50, 50 ), Release to ]


frigate : List Msg
frigate =
    [ Show Hulls, Choose "Frigate", Copy ]


suite : Test
suite =
    describe "Designer"
        [ test "the copies of a design have a number" <|
            \() ->
                List.map Designer.newName [ "Scout", "Scout (2)", "Scout (9)", "Scout (x)", "2)", String.repeat 28 "a" ]
                    |> Expect.equal [ "Scout (2)", "Scout (3)", "Scout (0)", "Scout (x) (2)", "2) (2)", String.repeat 28 "a" ]
        , test "a part goes to a slot one by one, by 4 or as many as possible" <|
            withTurn
                (\turn ->
                    [ [ click 3 ]
                    , [ click 3, click 3 ]
                    , [ ClickSlot 2 { shift = True, ctrl = False } ]
                    , [ ClickSlot 3 { shift = False, ctrl = True } ]
                    , [ click 1 ]
                    ]
                        |> List.map (\clicks -> after turn (frigate ++ ClickPart "Tritanium" :: clicks) |> plan |> Tuple.second |> List.map Tuple.second)
                        |> Expect.equal [ [ 0, 0, 0, 1 ], [ 0, 0, 0, 2 ], [ 0, 0, 3, 0 ], [ 0, 0, 0, 2 ], [ 0, 0, 0, 0 ] ]
                )
        , test "the mouse drags parts from the list, between slots and out of them" <|
            withTurn
                (\turn ->
                    let
                        armor from count =
                            drag { part = "Tritanium", from = from, count = count }

                        full =
                            armor Nothing 1000 (OverSlot 2)
                    in
                    [ full
                    , armor Nothing 1 (OverSlot 2)
                    , full ++ armor (Just 2) 1 (OverSlot 3)
                    , full ++ armor (Just 2) 3 (OverSlot 3)
                    , full ++ armor (Just 2) 3 OverParts
                    , full ++ armor (Just 2) 1 OverParts

                    -- Not a slot, one that cannot have it, a full one, the same one, and a click
                    , full ++ armor (Just 2) 3 Elsewhere
                    , full ++ armor (Just 2) 3 (OverSlot 1)
                    , full ++ armor Nothing 1 (OverSlot 2)
                    , full ++ armor (Just 2) 1 (OverSlot 2)
                    , full ++ [ Press { part = "Tritanium", from = Just 2, count = 1 } ( 0, 0 ), Release (OverSlot 3) ]

                    -- The button was released outside the window
                    , full ++ [ Press { part = "Tritanium", from = Just 2, count = 1 } ( 0, 0 ), Move { pressed = False } (OverSlot 3) ( 50, 50 ), Release (OverSlot 3) ]
                    ]
                        |> List.map (\moves -> after turn (frigate ++ moves) |> plan |> Tuple.second |> List.map Tuple.second)
                        |> Expect.equal
                            ([ [ 0, 0, 3, 0 ], [ 0, 0, 1, 0 ], [ 0, 0, 2, 1 ], [ 0, 0, 1, 2 ], [ 0, 0, 0, 0 ], [ 0, 0, 2, 0 ] ]
                                ++ List.repeat 6 [ 0, 0, 3, 0 ]
                            )
                )
        , test "a slot gets all that it can have of the part that is chosen after it" <|
            withTurn
                (\turn ->
                    after turn (frigate ++ [ click 0, ClickPart "Quick Jump 5", click 0, click 2, ClickPart "Tritanium", Put 2 2 ])
                        |> plan
                        |> Expect.equal ( "Frigate", [ ( "Quick Jump 5", 1 ), ( "", 0 ), ( "Tritanium", 2 ), ( "", 0 ) ] )
                )
        , test "the player chooses the picture" <|
            withTurn
                (\turn ->
                    after turn (frigate ++ [ SetPicture 2, ClickPart "Tritanium", click 2 ])
                        |> .editing
                        |> Maybe.map (.plan >> .picture)
                        |> Expect.equal (Just 2)
                )
        , test "another part replaces the one of the slot" <|
            withTurn
                (\turn ->
                    after turn (frigate ++ [ ClickPart "Tritanium", click 2, click 2, ClickPart "Tritanium", ClickPart "Rhino Scanner", click 2 ])
                        |> plan
                        |> Tuple.second
                        |> List.drop 2
                        |> List.head
                        |> Expect.equal (Just ( "Rhino Scanner", 1 ))
                )
        , test "the game tells why a hull refuses a part" <|
            withTurn
                (\turn ->
                    after turn (frigate ++ [ ClickPart "Transport Cloaking" ])
                        |> .said
                        |> Expect.equal (Just "The Transport Cloaking module may not be placed on a hull that could possibly be used for offensive purposes.")
                )
        , test "a copy has the same parts, and a change keeps the name and the number" <|
            withTurn
                (\turn ->
                    [ after turn [ Copy ], after turn [ Choose "0", Edit ] ]
                        |> List.map (\state -> ( plan state |> Tuple.first, state.editing |> Maybe.andThen .number, plan state |> Tuple.second |> List.map Tuple.second ))
                        |> Expect.equal
                            [ ( "Smaugarian Peeping Tom (2)", Nothing, [ 1, 1, 1 ] )
                            , ( "Smaugarian Peeping Tom", Just 0, [ 1, 1, 1 ] )
                            ]
                )
        , test "only the hull of the others is known" <|
            withTurn
                (\turn ->
                    after turn [ Show Others, Copy ]
                        |> plan
                        |> Expect.equal ( "Scout", [ ( "", 0 ), ( "", 0 ), ( "", 0 ) ] )
                )
        ]
