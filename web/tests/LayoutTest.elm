module LayoutTest exposing (suite)

import Expect
import Layout exposing (Border(..), Layout(..), Pane(..), Part(..), Sizes)
import Settings exposing (Settings)
import Test exposing (Test, describe, test)
import Tiles exposing (Panel(..), Tile(..))


sizes : Sizes
sizes =
    { width = 440, messages = 170, summary = 300, aside = 380, below = 240 }


screen : Maybe { width : Float, height : Float }
screen =
    Just { width = 1000, height = 800 }


one : { isTogether : Bool, isBetween : Bool }
one =
    { isTogether = False, isBetween = False }


together : { isTogether : Bool, isBetween : Bool }
together =
    { one | isTogether = True }


first : Settings
first =
    Settings.init


{-| Which panels there are.
-}
panels : Layout -> Settings -> List Bool
panels layout settings =
    [ LeftPanel, RightPanel, BottomPanel ] |> List.map (\panel -> Layout.has (Whole panel) (Layout.geometry layout settings))


sendTile : Panel -> Tile -> Settings -> Settings
sendTile panel tile settings =
    let
        tiles =
            Layout.tilesOf settings
    in
    Layout.setTiles { tiles | planet = Tiles.send panel tile tiles.planet } settings


suite : Test
suite =
    describe "Layout"
        [ test "the window gives the layout until the player chooses" <|
            \() ->
                [ ( 1920, 1080 ), ( 1920, 720 ), ( 1280, 1024 ) ]
                    |> List.map (\( width, height ) -> { width = width, height = height })
                    |> List.concatMap (\window -> [ Layout.now window Layout.init, Layout.now window (Layout.choose Small first).layout ])
                    |> Expect.equal [ Large, Small, Medium, Small, Medium, Small ]
        , test "a border changes its pane" <|
            \() ->
                [ Layout.resize screen one Beside 30, Layout.resize screen one OverMessages 30, Layout.resize screen one OverSummary 30 ]
                    |> List.map (\change -> change sizes)
                    |> Expect.equal [ { sizes | width = 470 }, { sizes | messages = 200 }, { sizes | summary = 330 } ]
        , test "in the Large layout the messages give their place to the summary under them" <|
            \() ->
                [ Layout.resize screen together OverSummary 30 sizes, Layout.resize screen together OverSummary -50 sizes ]
                    |> Expect.equal [ { sizes | summary = 330, messages = 140 }, { sizes | summary = 250, messages = 220 } ]
        , test "no pane disappears" <|
            \() ->
                [ Beside, OverMessages, OverSummary, BesideAside, OverBelow ]
                    |> List.concatMap (\border -> [ Layout.resize screen one border -2000 sizes, Layout.resize screen one border 2000 sizes ])
                    |> Expect.equal
                        [ { sizes | width = 210 }
                        , { sizes | width = 700 }
                        , { sizes | messages = 110 }
                        , { sizes | messages = 320 }
                        , { sizes | summary = 90 }
                        , { sizes | summary = 400 }
                        , { sizes | aside = 210 }
                        , { sizes | aside = 350 }
                        , { sizes | below = 90 }
                        , { sizes | below = 400 }
                        ]
        , test "the map keeps a place between two panels" <|
            \() -> Layout.resize screen { one | isBetween = True } Beside 2000 sizes |> Expect.equal { sizes | width = 400 }
        , test "each layout has its panels, and a panel without anything is not there" <|
            \() ->
                [ panels Large first
                , panels Large2 first
                , panels Medium first
                , panels Large (sendTile RightPanel Production first)
                , panels Medium { first | layout = Layout.send Medium Summary RightPanel first.layout }
                ]
                    |> Expect.equal
                        [ [ True, False, False ], [ True, True, False ], [ True, False, True ], [ True, True, False ], [ True, True, False ] ]
        , test "a chosen layout puts everything back" <|
            \() ->
                sendTile BottomPanel Production { first | layout = Layout.send Large Messages RightPanel first.layout }
                    |> Layout.choose Large
                    |> Layout.geometry Large
                    |> Expect.equal (Layout.geometry Large first)
        , test "a saved layout comes back as it was, and does not change the others" <|
            \() ->
                let
                    saved =
                        sendTile RightPanel Production first |> Layout.choose Medium |> sendTile RightPanel Status |> Layout.save Medium "Mine"

                    changed =
                        sendTile BottomPanel Minerals saved

                    openAgain settings =
                        case settings.layout.saved of
                            [ mine ] ->
                                { settings | layout = Layout.open mine settings.layout }

                            _ ->
                                first
                in
                Expect.all
                    [ \() -> panels Medium changed |> Expect.equal [ True, True, True ]
                    , \() -> Expect.notEqual (Layout.tilesOf changed) (Layout.tilesOf saved)
                    , \() -> openAgain changed |> Expect.equal saved
                    , \() -> Layout.choose Large changed |> openAgain |> Layout.tilesOf |> Expect.equal (Layout.tilesOf saved)
                    , \() -> (Layout.save Medium "Mine" changed).layout.saved |> List.map .tiles |> Expect.equal [ Layout.tilesOf changed ]
                    , \() -> Layout.delete "Mine" changed.layout |> .saved |> Expect.equal []
                    ]
                    ()
        ]
