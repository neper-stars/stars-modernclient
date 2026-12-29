module GroundTest exposing (suite)

import Expect
import Map.Ground
import Set
import Test exposing (Test, describe, test)
import Turn exposing (Relation(..))


suite : Test
suite =
    describe "Minefields"
        [ test "no dot of a kind or of a player hides another one" <|
            \() ->
                let
                    all =
                        [ "Standard", "Heavy", "Speed Bump" ] |> List.concatMap (\kind -> List.concatMap (Map.Ground.dots kind) [ Self, Friend, Enemy ])
                in
                Set.size (Set.fromList all) |> Expect.equal (List.length all)
        , test "they are in the tile of 8 pixels" <|
            \() ->
                Map.Ground.dots "Heavy" Enemy |> List.all (\( x, y ) -> x >= 0 && x < 8 && y >= 0 && y < 8) |> Expect.equal True
        ]
