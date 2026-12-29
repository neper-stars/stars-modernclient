module PictureTest exposing (suite)

import Artwork
import Example
import Expect
import Json.Decode as Decode
import Picture
import Set
import Test exposing (Test, describe, test)
import Turn exposing (PlanetId(..), Technology)


{-| None if the turn cannot be read.
-}
technologies : List Technology
technologies =
    Decode.decodeString Turn.decoder Example.turn |> Result.map .technologies |> Result.withDefault []


missing : List String -> List String
missing wanted =
    Set.diff (Set.fromList wanted) (Set.fromList Artwork.names) |> Set.toList


suite : Test
suite =
    describe "Picture"
        [ test "every technology has its place in the list of the artwork" <|
            \() ->
                Expect.all
                    [ List.length >> Expect.atLeast 200
                    , List.map Picture.technologyName >> missing >> Expect.equal []
                    ]
                    technologies
        , test "so do the four pictures of every hull" <|
            \() ->
                technologies
                    |> List.filterMap (\one -> one.hull |> Maybe.map (\hull -> List.range 0 3 |> List.map (Picture.hullName hull.starbase one.name)))
                    |> List.concat
                    |> missing
                    |> Expect.equal []
        , test "and every slot of a hull" <|
            \() ->
                technologies
                    |> List.filterMap .hull
                    |> List.concatMap .slots
                    |> List.map (\{ kinds } -> Picture.slotName kinds |> Maybe.map ((++) "slots/") |> Maybe.withDefault (String.join " " kinds))
                    |> missing
                    |> Expect.equal []
        , test "and the 28 planets, that share the pictures when there are fewer" <|
            \() ->
                Expect.all
                    [ \_ -> missing Picture.planetNames |> Expect.equal []
                    , \_ -> List.map (PlanetId >> Picture.planetAmong Picture.planetNames) [ 0, 19, 20 ] |> Expect.equal [ Just "planets/planet-09", Just "planets/planet-28", Just "planets/planet-01" ]
                    , \_ -> List.map (PlanetId >> Picture.planetAmong [ 'a', 'b', 'c' ]) [ 0, 1, 2 ] |> Expect.equal [ Just 'c', Just 'a', Just 'b' ]
                    , \_ -> Picture.planetAmong [] (PlanetId 3) |> Expect.equal (Nothing |> Maybe.map String.toInt)
                    ]
                    ()
        , test "and what else is in space" <|
            \() ->
                [ "Salvage", "Mineral Packet", "Wormhole", "Mystery Trader" ]
                    |> List.map Picture.objectName
                    |> (++) (List.map (\name -> Picture.technologyName { name = name, category = "Mine Layers" }) [ "Mine Dispenser 40", "Heavy Dispenser 50", "Speed Trap 20" ])
                    |> missing
                    |> Expect.equal []
        , test "names become names of files" <|
            \() ->
                [ ( "Engines", "Settler's Delight" ), ( "Orbital", "Stargate any/300" ), ( "Terraforming", "Total Terraform ±10" ), ( "Beam Weapons", "X-Ray Laser" ), ( "Ship Hulls", "B-17 Bomber" ) ]
                    |> List.map (\( category, name ) -> Picture.technologyName { category = category, name = name })
                    |> Expect.equal
                        [ "technologies/engines/settlers-delight"
                        , "technologies/orbital/stargate-any-300"
                        , "technologies/terraforming/total-terraform-10"
                        , "technologies/beam-weapons/x-ray-laser"
                        , "ships/b-17-bomber-1"
                        ]
        ]
