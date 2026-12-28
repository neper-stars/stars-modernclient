module LayoutTest exposing (suite)

import Expect
import Layout exposing (Border(..), Layout(..), Sizes)
import Test exposing (Test, describe, test)


sizes : Sizes
sizes =
    { width = 440, messages = 170, summary = 300 }


screen : Maybe { width : Float, height : Float }
screen =
    Just { width = 1000, height = 800 }


suite : Test
suite =
    describe "Layout"
        [ test "the window gives the layout until the player chooses" <|
            \() ->
                [ ( 1920, 1080 ), ( 1920, 720 ), ( 1280, 1024 ) ]
                    |> List.map (\( width, height ) -> { width = width, height = height })
                    |> List.concatMap (\window -> [ Layout.now window Layout.init, Layout.now window (Layout.choose Small Layout.init) ])
                    |> Expect.equal [ Large, Small, Medium, Small, Medium, Small ]
        , test "a border changes its pane" <|
            \() ->
                [ Layout.resize screen Medium Beside 30, Layout.resize screen Medium OverMessages 30, Layout.resize screen Medium OverSummary 30 ]
                    |> List.map (\change -> change sizes)
                    |> Expect.equal [ { sizes | width = 470 }, { sizes | messages = 200 }, { sizes | summary = 330 } ]
        , test "in the Large layout the messages give their place to the summary under them" <|
            \() ->
                [ Layout.resize screen Large OverSummary 30 sizes, Layout.resize screen Large OverSummary -50 sizes ]
                    |> Expect.equal [ { sizes | summary = 330, messages = 140 }, { sizes | summary = 250, messages = 220 } ]
        , test "no pane disappears" <|
            \() ->
                [ Beside, OverMessages, OverSummary ]
                    |> List.concatMap (\border -> [ Layout.resize screen Medium border -2000 sizes, Layout.resize screen Medium border 2000 sizes ])
                    |> Expect.equal
                        [ { sizes | width = 210 }
                        , { sizes | width = 700 }
                        , { sizes | messages = 110 }
                        , { sizes | messages = 320 }
                        , { sizes | summary = 90 }
                        , { sizes | summary = 400 }
                        ]
        ]
