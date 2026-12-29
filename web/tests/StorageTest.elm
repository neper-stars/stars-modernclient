module StorageTest exposing (suite)

import Choice
import Dict
import Example
import Expect
import Json.Decode as Decode
import Json.Encode as Encode
import Layout
import Map.Circle as Circle
import Settings exposing (Settings, View(..))
import Settings.Storage as Storage exposing (Saved)
import Slots
import Table
import Templates
import Test exposing (Test, describe, test)
import Tiles exposing (Panel(..))
import Turn exposing (CargoKind(..), Product(..), Relation(..), ShipClass(..), TransportAction(..), Turn)
import ZipOrders


{-| Through text, as in the browser.
-}
again : Saved -> Saved
again saved =
    Storage.encode saved |> Encode.encode 0 |> read


settingsAgain : Settings -> Settings
settingsAgain settings =
    again { settings = settings, games = [] } |> .settings


read : String -> Saved
read text =
    Decode.decodeString Decode.value text |> Result.withDefault Encode.null |> Storage.decode


first : Settings
first =
    Settings.init


suite : Test
suite =
    describe "Settings.Storage"
        [ test "every setting is found again" <|
            \() ->
                let
                    -- All different from the first values
                    settings =
                        { view = Population
                        , names = False
                        , ships = True
                        , routes = False
                        , scanners = False
                        , playerColors = True
                        , scannerPercent = 35
                        , minefields = False
                        , minefieldsOf = Choice.none |> Choice.flip Friend
                        , idleOnly = True

                        -- For each game: see below
                        , designFilter = first.designFilter
                        , designs = first.designs
                        , classFilter = True
                        , classes = Choice.none |> Choice.flip Bomber
                        , mineralScale = 100
                        , battleSpeed = 4
                        , zipOrders =
                            ZipOrders.edit [ { cargo = Colonists, action = LoadExactly, amount = 25 }, { cargo = Fuel, action = LoadDunnage, amount = 0 } ] first.zipOrders
                                |> ZipOrders.update (Slots.Choose 3)
                                |> ZipOrders.update Slots.Import
                                |> ZipOrders.update (Slots.ChangeName "Settlers")
                                |> ZipOrders.update Slots.AcceptName
                                |> ZipOrders.accept
                        , tiles = { fleet = first.tiles.fleet |> Tiles.toggle Tiles.Location, planet = first.tiles.planet |> Tiles.toggle Tiles.Status }
                        , layout =
                            let
                                layout =
                                    first.layout

                                saved =
                                    { name = "Mine", base = Layout.Large2, sizes = { width = 310, messages = 210, summary = 260, aside = 330, below = 220 }, places = { messages = BottomPanel, summary = RightPanel }, tiles = { fleet = first.tiles.fleet |> Tiles.send RightPanel Tiles.Location, planet = first.tiles.planet |> Tiles.send BottomPanel Tiles.Status } }
                            in
                            { layout
                                | chosen = Just Layout.Small
                                , places = Just { messages = RightPanel, summary = LeftPanel }
                                , custom = Just { saved | name = "Changed" }
                                , saved = [ saved ]
                                , toolbar = False
                                , large = { width = 300, messages = 200, summary = 250, aside = 320, below = 210 }
                                , large2 = { width = 301, messages = 201, summary = 251, aside = 321, below = 211 }
                                , medium = { width = 500, messages = 180, summary = 130, aside = 340, below = 230 }
                            }
                        , reports =
                            { planets = { sort = { column = "Minerals", part = "Boranium", descending = True }, before = Just { column = "Cap", part = "", descending = False }, hidden = [ "Mine", "Fact" ] }
                            , fleets = Table.sortedBy "Mass"
                            , othersFleets = Table.sortedBy "Warp"
                            , battles = Table.sortedBy "Sides"
                            }
                        }
                in
                settingsAgain settings |> Expect.equal settings
        , test "every view, relation and class has a name" <|
            \() ->
                List.map (\view -> { first | view = view }) [ Normal, Surface, Concentration, Value, Population, NoPlayers ]
                    ++ List.map (\relation -> { first | minefieldsOf = Choice.flip relation Choice.all }) [ Self, Friend, Neutral, Enemy ]
                    ++ List.map (\class -> { first | classes = Choice.flip class Choice.none }) [ Colony, Freighter, Scout, Warship, Utility, Bomber, Miner, FuelTransport ]
                    |> List.filter (\settings -> settingsAgain settings /= settings)
                    |> Expect.equal []
        , test "nothing saved, or something else" <|
            \() ->
                [ "null", "[1]", "\"text\"", "{}" ]
                    |> List.map read
                    |> Expect.equal (List.repeat 4 { settings = first, games = [] })
        , test "the layout of version 0.2.0, and a damaged one of the player" <|
            \() ->
                let
                    layout =
                        read """{"layout": {"chosen": "medium", "toolbar": false, "saved": [{"name": "Mine"}], "large": {"width": 300, "messages": 200, "summary": 250}, "medium": {"width": 500, "messages": 180, "summary": 130}}}""" |> .settings |> .layout
                in
                ( layout.chosen, layout.saved, layout.medium )
                    |> Expect.equal ( Just Layout.Medium, [], { width = 500, messages = 180, summary = 130, aside = first.layout.medium.aside, below = 130 } )
        , test "a wrong value does not lose the others" <|
            \() ->
                read """{"names": false, "view": "hologram", "scannerPercent": 0, "mineralScale": 3, "battleSpeed": 6, "classes": {"only": ["scout", "sorcerer"]}, "ships": 1, "games": [{"key": 3}]}"""
                    |> Expect.equal { settings = { first | names = False }, games = [] }
        , test "the designs and the place are those of the game and of the player" <|
            \() ->
                withTurn
                    (\turn ->
                        let
                            chosen =
                                first |> Settings.chooseDesigns [ 0, 1 ] (Choice.flip 1)

                            filters =
                                Dict.fromList [ ( 53, True ), ( 145, False ) ]

                            templates =
                                Templates.edit turn.colonies Templates.init
                                    |> Templates.update { items = [], leftovers = False } (Slots.Choose 2)
                                    |> Templates.update { items = [], leftovers = False } Slots.Import
                                    |> Templates.update { items = [ { product = Structure "mine", auto = True, count = 50 } ], leftovers = True } Slots.AcceptName
                                    |> Templates.order turn.colonies
                                    |> Tuple.first

                            circles =
                                [ { center = { x = 1201, y = 1307 }, end = { x = 1289, y = 1239 }, name = "Scanner", color = "Blue" }, Circle.init { x = 1, y = 2 } { x = 3, y = 4 } ]

                            place =
                                { x = 1201.25, y = 1307.5, scale = 2.75 }

                            saved =
                                read "null" |> Storage.remember turn { settings = chosen, place = Just place, filters = filters, templates = templates, circles = circles } |> again
                        in
                        [ turn, { turn | year = turn.year + 1 }, { turn | id = "another" }, { turn | player = 1 } ]
                            |> List.map (\opened -> Storage.open opened saved)
                            |> Expect.equal (List.repeat 2 { settings = chosen, place = Just place, filters = filters, templates = templates, circles = circles } ++ List.repeat 2 { settings = first, place = Nothing, filters = Dict.empty, templates = Templates.init, circles = [] })
                    )
        , test "settings that are for all games stay when another one is opened" <|
            \() ->
                withTurn
                    (\turn ->
                        read "null"
                            |> Storage.remember turn { settings = { first | names = False }, place = Nothing, filters = Dict.empty, templates = Templates.init, circles = [] }
                            |> Storage.open { turn | id = "another" }
                            |> Expect.equal { settings = { first | names = False }, place = Nothing, filters = Dict.empty, templates = Templates.init, circles = [] }
                    )
        , test "remembers the last 50 games" <|
            \() ->
                withTurn
                    (\turn ->
                        List.range 1 60
                            |> List.foldl (\number -> Storage.remember { turn | id = String.fromInt number } { settings = first, place = Nothing, filters = Dict.empty, templates = Templates.init, circles = [] }) (read "null")
                            |> .games
                            |> List.map .key
                            |> Expect.equal (List.range 11 60 |> List.reverse |> List.map (\number -> String.fromInt number ++ "/0"))
                    )
        ]


withTurn : (Turn -> Expect.Expectation) -> Expect.Expectation
withTurn check =
    case Decode.decodeString Turn.decoder Example.turn of
        Ok turn ->
            check turn

        Err error ->
            Expect.fail (Decode.errorToString error)
