module TechnologiesTest exposing (suite, technology)

import Dict
import Expect
import Technologies exposing (Move(..))
import Test exposing (Test, describe, test)
import Turn exposing (Technology)


technology : String -> String -> Maybe Int -> Technology
technology category name research =
    { name = name
    , levels = Dict.empty
    , category = category
    , useful = True
    , research = research
    , bleedingEdge = False
    , cost = { minerals = { ironium = 0, boranium = 0, germanium = 0 }, resources = 0 }
    , mass = 0
    , stats = []
    , texts = []
    , warning = ""
    , requirement = ""
    , fuel = []
    , safeWarp = 0
    , coverage = []
    , hull = Nothing
    , part = Nothing
    }


technologies : List Technology
technologies =
    [ technology "Engines" "Quick Jump 5" (Just 0)
    , technology "Engines" "Fuel Mizer" Nothing
    , technology "Armor" "Tritanium" (Just 0)
    , technology "Armor" "Crobmnium" (Just 50)
    ]


suite : Test
suite =
    let
        init =
            Technologies.init

        names state =
            Technologies.listed technologies state |> List.map .name
    in
    describe "Technologies"
        [ test "are by category, and those of a category keep their order" <|
            \() -> names init |> Expect.equal [ "Tritanium", "Crobmnium", "Quick Jump 5", "Fuel Mizer" ]
        , test "can be only those of a category, or those that are available" <|
            \() ->
                [ names { init | category = Just "Engines" }, names { init | available = True } ]
                    |> Expect.equal [ [ "Quick Jump 5", "Fuel Mizer" ], [ "Tritanium", "Quick Jump 5" ] ]
        , test "Next and Prev go round" <|
            \() ->
                [ [ Next ], [ Next, Next, Next, Next ], [ Previous ], [ Next, Previous ] ]
                    |> List.map (List.foldl (\direction -> Technologies.move direction technologies) init >> .shown)
                    |> Expect.equal [ Just "Crobmnium", Just "Tritanium", Just "Fuel Mizer", Just "Tritanium" ]
        ]
