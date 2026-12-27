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
                                        Object.near viewport (Viewport.toScreen viewport fleet.position) turn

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
        , test "a click far from everything selects nothing" <|
            \() -> withTurn (Object.near viewport ( -5000, 0 ) >> Expect.equal [])
        ]
