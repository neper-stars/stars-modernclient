module MapTest exposing (suite)

import Example
import Expect exposing (FloatingPointTolerance(..))
import Json.Decode as Decode
import Map.Object as Object exposing (Object)
import Map.Viewport as Viewport exposing (Viewport)
import Test exposing (Test, describe, test)
import Turn exposing (Turn)


viewport : Viewport
viewport =
    Viewport.fit { width = 1000, height = 700 } [ { x = 1000, y = 1000 }, { x = 1400, y = 1400 } ]


withTurn : (Turn -> Expect.Expectation) -> Expect.Expectation
withTurn check =
    case Decode.decodeString Turn.decoder Example.turn of
        Ok turn ->
            check turn

        Err error ->
            Expect.fail (Decode.errorToString error)


near : ( Float, Float ) -> ( Float, Float ) -> Expect.Expectation
near ( x, y ) =
    Expect.all
        [ Tuple.first >> Expect.within (Absolute 0.001) x
        , Tuple.second >> Expect.within (Absolute 0.001) y
        ]


suite : Test
suite =
    describe "Map"
        [ test "the north is at the top" <|
            \() ->
                Tuple.second (Viewport.toScreen viewport { x = 1200, y = 1400 })
                    |> Expect.lessThan (Tuple.second (Viewport.toScreen viewport { x = 1200, y = 1000 }))
        , test "the whole map fits" <|
            \() -> Viewport.toScreen viewport { x = 1200, y = 1200 } |> near ( 500, 350 )
        , test "zooming keeps what is under the pointer" <|
            \() ->
                let
                    place =
                        { x = 1100, y = 1300 }

                    pointer =
                        Viewport.toScreen viewport place
                in
                Viewport.toScreen (Viewport.zoomAt pointer 2.5 viewport) place |> near pointer
        , test "what is under two fingers stays there" <|
            \() ->
                let
                    ( left, right ) =
                        ( { x = 1100, y = 1300 }, { x = 1300, y = 1300 } )

                    ( ( x1, y1 ), ( x2, y2 ) ) =
                        ( Viewport.toScreen viewport left, Viewport.toScreen viewport right )

                    -- Closer and lower: rotation is not followed
                    fingers =
                        ( ( x1 + 50, y1 + 30 ), ( x2 - 20, y2 + 30 ) )

                    after =
                        Viewport.pinch ( ( x1, y1 ), ( x2, y2 ) ) fingers viewport
                in
                Expect.all
                    [ \() -> Viewport.toScreen after left |> near (Tuple.first fingers)
                    , \() -> Viewport.toScreen after right |> near (Tuple.second fingers)
                    ]
                    ()
        , test "a place is the same after the map is closed" <|
            \() ->
                let
                    size =
                        { width = 1000, height = 700 }

                    again =
                        Viewport.at size (Viewport.place size viewport)
                in
                Viewport.toScreen again { x = 1201, y = 1307 } |> near (Viewport.toScreen viewport { x = 1201, y = 1307 })
        , test "the middle of the screen stays there in another window" <|
            \() ->
                Viewport.at { width = 390, height = 440 } { x = 1201, y = 1307, scale = 3 }
                    |> (\small -> Viewport.toScreen small { x = 1201, y = 1307 })
                    |> near ( 195, 220 )
        , test "a point off the screen can be centered" <|
            \() ->
                let
                    ( size, place ) =
                        ( { width = 1000, height = 700 }, { x = 5000, y = 5000 } )

                    centered =
                        Viewport.center size place viewport
                in
                ( Viewport.contains size viewport place, Viewport.contains size centered place, Viewport.toScreen centered place )
                    |> (\( before, after, screen ) ->
                            Expect.all
                                [ \() -> Expect.equal ( False, True ) ( before, after )
                                , \() -> near ( 500, 350 ) screen
                                ]
                                ()
                       )
        , test "centering stops at the borders of the map" <|
            \() ->
                let
                    ( size, planets ) =
                        ( { width = 1000, height = 700 }, [ { x = 1000, y = 1000 }, { x = 1400, y = 1400 } ] )

                    closer =
                        Viewport.zoomAt ( 500, 350 ) 4 viewport

                    go place from =
                        Viewport.centerWithin planets size place from

                    middle =
                        { x = 1230, y = 1180 }

                    corner =
                        go { x = 1000, y = 1000 } closer
                in
                Expect.all
                    [ \() -> Viewport.toScreen (go middle closer) middle |> near ( 500, 350 )
                    , \() -> Viewport.toScreen corner { x = 1000, y = 1000 } |> near ( 40, 660 )

                    -- All of it is on the screen: nothing moves
                    , \() -> go { x = 1000, y = 1000 } viewport |> (\now -> Viewport.toScreen now middle) |> near (Viewport.toScreen viewport middle)
                    ]
                    ()
        , test "F selects the first planet, then the first fleet" <|
            \() ->
                withTurn
                    (\turn ->
                        let
                            planet =
                                Object.first Nothing turn

                            owner object =
                                case object of
                                    Just (Object.Planet item) ->
                                        ( "planet", item.owner )

                                    Just (Object.Fleet fleet) ->
                                        ( "fleet", Just fleet.owner )

                                    _ ->
                                        ( "nothing", Nothing )
                        in
                        ( owner planet, owner (Object.first planet turn) )
                            |> Expect.equal ( ( "planet", Just 0 ), ( "fleet", Just 0 ) )
                    )
        , test "the moved image is where a new one would be" <|
            \() ->
                let
                    place =
                        { x = 1100, y = 1300 }

                    now =
                        viewport |> Viewport.zoomAt ( 200, 100 ) 1.7 |> Viewport.moveBy 30 -50

                    moved =
                        Viewport.transform viewport now

                    ( x, y ) =
                        Viewport.toScreen viewport place
                in
                ( x * moved.scale + moved.x, y * moved.scale + moved.y )
                    |> near (Viewport.toScreen now place)
        , test "the image is drawn again before its border is visible" <|
            \() ->
                [ Viewport.moveBy 290 0, Viewport.moveBy 310 0, Viewport.moveBy 0 -310 ]
                    |> List.map (\move -> Viewport.covers { width = 1000, height = 700 } 300 viewport (move viewport))
                    |> Expect.equal [ True, False, False ]
        , test "clicking again goes through all that is at a place" <|
            \() ->
                withTurn
                    (\turn ->
                        case List.filter (\fleet -> List.any (\planet -> planet.position == fleet.position) turn.planets) turn.fleets of
                            fleet :: _ ->
                                let
                                    objects =
                                        Object.near 14 viewport (Viewport.toScreen viewport fleet.position) turn

                                    step _ selected =
                                        Object.next selected objects
                                in
                                Expect.all
                                    [ \() -> Expect.greaterThan 1 (List.length objects)
                                    , \() -> List.foldl step Nothing objects |> Expect.equal (List.head (List.reverse objects))
                                    , \() -> List.foldl step Nothing (List.append objects [ Object.Fleet fleet ]) |> Expect.equal (List.head objects)
                                    ]
                                    ()

                            [] ->
                                Expect.fail "no fleet in orbit in the example"
                    )
        , test "a packet goes to its planet" <|
            \() ->
                withTurn
                    (\turn ->
                        case turn.planets of
                            planet :: _ ->
                                Object.Packet
                                    { position = { x = planet.position.x - 30, y = planet.position.y + 40 }
                                    , owner = turn.player
                                    , number = 0
                                    , warp = 7
                                    , destination = planet.id
                                    , minerals = { ironium = 1, boranium = 2, germanium = 3 }
                                    , capacity = 6
                                    }
                                    |> Object.motion turn
                                    |> Expect.equal (Just { warp = 7, course = { x = 0.6, y = -0.8 } })

                            [] ->
                                Expect.fail "no planet in the example"
                    )
        , test "a click far from everything selects nothing" <|
            \() -> withTurn (Object.near 14 viewport ( -5000, 0 ) >> Expect.equal [])
        ]
