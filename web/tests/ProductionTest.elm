module ProductionTest exposing (suite)

import Expect
import Production exposing (Msg(..), State)
import Test exposing (Test, describe, test)
import Turn exposing (Buildable, Product(..), QueueItem)


buildable : Product -> Bool -> Int -> Maybe Int -> Buildable
buildable product auto inLine limit =
    { product = product, auto = auto, name = "", cost = { minerals = { ironium = 0, boranium = 0, germanium = 0 }, resources = 0 }, inLine = inLine, limit = limit }


products : List Buildable
products =
    [ buildable (ShipDesign 1) False 1020 Nothing
    , buildable (StarbaseDesign 1) False 1020 (Just 1)
    , buildable (Structure "factory") False 1020 (Just 15)
    , buildable (Structure "factory") True 1020 Nothing
    , buildable (Structure "alchemy") True 1 Nothing
    ]


ships : Int -> QueueItem
ships count =
    { product = ShipDesign 1, auto = False, count = count }


factories : Int -> QueueItem
factories count =
    { product = Structure "factory", auto = False, count = count }


start : List QueueItem -> Int -> State
start items line =
    { items = items, leftovers = False, product = Nothing, line = line, amount = 1 }


play : List Msg -> State -> ( List QueueItem, Int )
play msgs state =
    List.foldl (Production.update products) state msgs |> (\end -> ( end.items, end.line ))


ship : ( Product, Bool )
ship =
    ( ShipDesign 1, False )


factory : ( Product, Bool )
factory =
    ( Structure "factory", False )


suite : Test
suite =
    describe "Production queue"
        [ test "Shift is for 10, Ctrl for 100, and both for as many as possible" <|
            \() ->
                let
                    with shift ctrl =
                        With { shift = shift, ctrl = ctrl }
                in
                [ [ with True False (AddThis ship) ]
                , [ with False True (AddThis ship) ]
                , [ with True True (AddThis ship) ]
                , [ with True True (AddThis factory) ]
                , [ with False True (AddThis ship), with True False Remove ]
                , [ with False True (AddThis ship), with True False (RemoveThis 1), Remove ]
                , [ with False True (AddThis ship), with True True Remove ]
                , [ SetAmount 1000, with False False (AddThis ship), with False True Remove ]
                ]
                    |> List.map (\msgs -> play msgs (start [] 0) |> Tuple.first)
                    |> Expect.equal [ [ ships 10 ], [ ships 100 ], [ ships 1020 ], [ factories 15 ], [ ships 90 ], [ ships 89 ], [], [ ships 900 ] ]
        , test "a product goes after the selected line, then grows" <|
            \() ->
                start [ factories 5, factories 1 ] 1
                    |> play [ AddThis ship, Add, SetAmount 10, Add ]
                    |> Expect.equal ( [ factories 5, ships 12, factories 1 ], 2 )
        , test "from the top, the first line grows when it has the same product" <|
            \() ->
                start [ ships 1, factories 1 ] 0
                    |> play [ AddThis ship ]
                    |> Expect.equal ( [ ships 2, factories 1 ], 1 )
        , test "automatic production is another product" <|
            \() ->
                start [ factories 1 ] 1
                    |> play [ AddThis ( Structure "factory", True ) ]
                    |> Expect.equal ( [ factories 1, { product = Structure "factory", auto = True, count = 1 } ], 2 )
        , test "the whole queue has no more than the planet can use" <|
            \() ->
                start [ factories 8, ships 1 ] 2
                    |> play [ SetAmount 10, AddThis factory, Add, AddThis ( StarbaseDesign 1, False ), Add ]
                    |> Expect.equal ( [ factories 8, ships 1, factories 7, { product = StarbaseDesign 1, auto = False, count = 1 } ], 4 )
        , test "a template replaces the automatic orders, at the end and only with what the planet can build" <|
            \() ->
                let
                    auto name count =
                        { product = Structure name, auto = True, count = count }

                    template =
                        { name = "", items = [ auto "alchemy" 1, auto "mine" 9, auto "factory" 7 ], leftovers = True }
                in
                start [ auto "factory" 3, ships 1, auto "alchemy" 1, factories 2 ] 4
                    |> play [ Apply template ]
                    |> Expect.equal ( [ ships 1, factories 2, auto "alchemy" 1, auto "factory" 7 ], 4 )
        , test "a line has a limit too" <|
            \() ->
                start [ ships 1000 ] 1
                    |> play [ SetAmount 100, AddThis ship, SetAmount 1000, AddThis ( Structure "alchemy", True ), Add ]
                    |> Expect.equal ( [ ships 1020, { product = Structure "alchemy", auto = True, count = 1 } ], 2 )
        , test "removing the last ones removes the line" <|
            \() ->
                start [ factories 1, ships 12, factories 2 ] 2
                    |> play [ SetAmount 10, Remove, Remove, Remove ]
                    |> Expect.equal ( [ factories 1 ], 1 )
        , test "the top of the queue cannot be removed nor moved" <|
            \() ->
                start [ ships 1, factories 1 ] 0
                    |> play [ Remove, Up, Down ]
                    |> Expect.equal ( [ ships 1, factories 1 ], 0 )
        , test "lines move, and stay selected" <|
            \() ->
                start [ ships 1, ships 2, ships 3 ] 1
                    |> play [ Down, Down, Down, Up ]
                    |> Expect.equal ( [ ships 2, ships 1, ships 3 ], 2 )
        ]
