module TilesTest exposing (suite)

import Expect
import Json.Decode as Decode
import Json.Encode as Encode
import Test exposing (Test, describe, test)
import Tiles exposing (Arrangement, Tile(..))


first : Arrangement
first =
    Tiles.init.fleet


columns : Arrangement -> ( List Tile, List Tile )
columns { left, right } =
    ( left, right )


press : List String -> Tile -> ( List Tile, List Tile )
press keys tile =
    keys
        |> List.filterMap (\key -> Tiles.direction key)
        |> List.foldl (\direction arrangement -> Tiles.step direction tile arrangement) first
        |> columns


suite : Test
suite =
    describe "Tiles"
        [ test "the arrows move a tile in its column, then to the other one" <|
            \() ->
                Expect.all
                    [ \_ -> press [ "ArrowUp" ] Waypoints |> Expect.equal ( [ Identity, Waypoints, Location, WaypointTask ], first.right )
                    , \_ -> press [ "ArrowDown" ] Waypoints |> Expect.equal ( [ Identity, Location, WaypointTask, Waypoints ], first.right )
                    , \_ -> press [ "ArrowDown", "ArrowDown" ] Waypoints |> Expect.equal ( [ Identity, Location, WaypointTask ], Waypoints :: first.right )
                    , \_ -> press [ "ArrowDown", "ArrowDown", "ArrowUp" ] Waypoints |> Expect.equal ( [ Identity, Location, WaypointTask, Waypoints ], first.right )
                    , \_ -> press [ "ArrowRight" ] Location |> Expect.equal ( [ Identity, Waypoints, WaypointTask ], [ FuelAndCargo, Location, Composition, OtherFleets ] )
                    , \_ -> press [ "ArrowLeft" ] OtherFleets |> Expect.equal ( [ Identity, Location, OtherFleets, Waypoints, WaypointTask ], [ FuelAndCargo, Composition ] )
                    ]
                    ()
        , test "nothing goes over the ends" <|
            \() ->
                [ press [ "ArrowUp" ] Identity, press [ "ArrowLeft" ] Location, press [ "ArrowDown" ] OtherFleets, press [ "ArrowRight" ] Composition ]
                    |> Expect.equal (List.repeat 4 (columns first))
        , test "a tile goes to another panel and comes back to its column" <|
            \() ->
                let
                    sent =
                        first |> Tiles.send Tiles.RightPanel Location |> Tiles.send Tiles.RightPanel Composition
                in
                Expect.all
                    [ \() -> ( sent.left, sent.right, sent.aside ) |> Expect.equal ( [ Identity, Waypoints, WaypointTask ], [ FuelAndCargo, OtherFleets ], [ Location, Composition ] )
                    , \() -> Tiles.sendAllHome sent |> columns |> Expect.equal ( [ Identity, Waypoints, WaypointTask, Location ], [ FuelAndCargo, OtherFleets, Composition ] )

                    -- With the arrows, only to a panel that is there
                    , \() -> Tiles.direction "ArrowRight" |> Maybe.map (\right -> Tiles.step right OtherFleets sent |> .aside) |> Expect.equal (Just [ Location, OtherFleets, Composition ])
                    ]
                    ()
        , test "a tile dropped on itself stays" <|
            \() -> Tiles.moveTo { side = Tiles.Left, before = Just Location } Location first |> Expect.equal first
        , test "a collapsed tile opens again" <|
            \() ->
                Expect.all
                    [ Tiles.toggle Location >> .collapsed >> Expect.equal [ Location ]
                    , Tiles.toggle Location >> Tiles.toggle Location >> Expect.equal first
                    ]
                    first
        , test "saved tiles: each one once, whatever was saved" <|
            \() ->
                Encode.object
                    [ ( "planet", Encode.object (List.map (\name -> ( name, Encode.list Encode.string [] )) [ "left", "right", "collapsed" ]) )
                    , ( "fleet"
                      , Encode.object
                            [ ( "left", Encode.list Encode.string [ "cargo", "cargo", "status", "radar" ] )
                            , ( "right", Encode.list Encode.string [ "task", "cargo" ] )
                            , ( "aside", Encode.list Encode.string [ "others", "task" ] )
                            , ( "collapsed", Encode.list Encode.string [ "task", "radar" ] )
                            ]
                      )
                    ]
                    |> Decode.decodeValue Tiles.decoder
                    |> Expect.equal
                        (Ok
                            { planet = Tiles.init.planet
                            , fleet = { left = [ FuelAndCargo, Identity, Location, Waypoints ], right = [ WaypointTask, Composition ], aside = [ OtherFleets ], below = [], collapsed = [ WaypointTask ] }
                            }
                        )
        ]
