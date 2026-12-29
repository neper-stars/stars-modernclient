module Settings.Storage exposing (Saved, decode, encode, open, remember)

{-| The settings as JSON, to find them again next time, and what is only for a game: the chosen designs, the
place of the map, its circles, and the production templates.

What cannot be read gets its first value, alone: the settings of an older or newer version of the client are still
good for the rest.

-}

import Choice exposing (Choice)
import Dict exposing (Dict)
import Json.Decode as Decode exposing (Decoder)
import Json.Encode as Encode
import Layout
import Map.Circle as Circle exposing (Circle)
import Map.Viewport exposing (Place)
import Report
import Settings exposing (Settings, View(..))
import Templates exposing (Templates)
import Tiles
import Turn exposing (Relation(..), ShipClass(..), Turn)
import ZipOrders


type alias Saved =
    { settings : Settings
    , games : List Game
    }


{-| `place` is Nothing for the whole map. `filters` are the topics of messages that the player hides or shows again.
-}
type alias Game =
    { key : String
    , designFilter : Bool
    , designs : Choice Int
    , place : Maybe Place
    , filters : Dict Int Bool
    , templates : Templates
    , circles : List Circle
    }


{-| A player of a game: friends can play on the same computer.
-}
keyOf : Turn -> String
keyOf turn =
    turn.id ++ "/" ++ String.fromInt turn.player


{-| The settings for a game, where its map was, the filters of its messages, its templates, and the circles of its map.
-}
open : Turn -> Saved -> { settings : Settings, place : Maybe Place, filters : Dict Int Bool, templates : Templates, circles : List Circle }
open turn { settings, games } =
    case List.filter (\game -> game.key == keyOf turn) games of
        game :: _ ->
            { settings = { settings | designFilter = game.designFilter, designs = game.designs }, place = game.place, filters = game.filters, templates = game.templates, circles = game.circles }

        [] ->
            { settings = { settings | designFilter = Settings.init.designFilter, designs = Settings.init.designs }, place = Nothing, filters = Dict.empty, templates = Templates.init, circles = [] }


{-| The last games come first.
-}
remember : Turn -> { settings : Settings, place : Maybe Place, filters : Dict Int Bool, templates : Templates, circles : List Circle } -> Saved -> Saved
remember turn state { games } =
    let
        settings =
            state.settings
    in
    { settings = settings
    , games =
        { key = keyOf turn, designFilter = settings.designFilter, designs = settings.designs, place = state.place, filters = state.filters, templates = state.templates, circles = state.circles }
            :: List.filter (\game -> game.key /= keyOf turn) games
            |> List.take mostGames
    }


mostGames : Int
mostGames =
    50


encode : Saved -> Encode.Value
encode { settings, games } =
    Encode.object
        [ ( "view", encodeNamed views settings.view )
        , ( "names", Encode.bool settings.names )
        , ( "ships", Encode.bool settings.ships )
        , ( "routes", Encode.bool settings.routes )
        , ( "scanners", Encode.bool settings.scanners )
        , ( "playerColors", Encode.bool settings.playerColors )
        , ( "scannerPercent", Encode.int settings.scannerPercent )
        , ( "minefields", Encode.bool settings.minefields )
        , ( "minefieldsOf", Choice.encode (encodeNamed relations) settings.minefieldsOf )
        , ( "idleOnly", Encode.bool settings.idleOnly )
        , ( "classFilter", Encode.bool settings.classFilter )
        , ( "classes", Choice.encode (encodeNamed classes) settings.classes )
        , ( "mineralScale", Encode.int settings.mineralScale )
        , ( "battleSpeed", Encode.int settings.battleSpeed )
        , ( "zipOrders", ZipOrders.encode settings.zipOrders )
        , ( "tiles", Tiles.encode settings.tiles )
        , ( "layout", Layout.encode settings.layout )
        , ( "reports", Report.encode settings.reports )
        , ( "games", Encode.list encodeGame games )
        ]


encodeGame : Game -> Encode.Value
encodeGame game =
    Encode.object
        [ ( "key", Encode.string game.key )
        , ( "designFilter", Encode.bool game.designFilter )
        , ( "designs", Choice.encode Encode.int game.designs )
        , ( "place", game.place |> Maybe.map encodePlace |> Maybe.withDefault Encode.null )
        , ( "filters", Dict.toList game.filters |> Encode.list (\( topic, filtered ) -> Encode.object [ ( "topic", Encode.int topic ), ( "filtered", Encode.bool filtered ) ]) )
        , ( "templates", Templates.encode game.templates )
        , ( "circles", Encode.list Circle.encode game.circles )
        ]


encodePlace : Place -> Encode.Value
encodePlace { x, y, scale } =
    Encode.object [ ( "x", Encode.float x ), ( "y", Encode.float y ), ( "scale", Encode.float scale ) ]


decode : Decode.Value -> Saved
decode value =
    { settings = decodeSettings value
    , games = Decode.decodeValue (Decode.field "games" (Decode.list Decode.value)) value |> Result.withDefault [] |> List.filterMap decodeGame
    }


decodeGame : Decode.Value -> Maybe Game
decodeGame =
    Decode.decodeValue
        (Decode.map7 Game
            (Decode.field "key" Decode.string)
            (Decode.field "designFilter" Decode.bool)
            (Decode.field "designs" (Choice.decoder Decode.int))
            (Decode.field "place" (Decode.nullable place))
            (Decode.oneOf [ Decode.field "filters" filters, Decode.succeed Dict.empty ])
            (Decode.oneOf [ Decode.field "templates" Templates.decoder, Decode.succeed Templates.init ])
            (Decode.oneOf [ Decode.field "circles" (Decode.list Circle.decoder), Decode.succeed [] ])
        )
        >> Result.toMaybe


filters : Decoder (Dict Int Bool)
filters =
    Decode.list (Decode.map2 Tuple.pair (Decode.field "topic" Decode.int) (Decode.field "filtered" Decode.bool)) |> Decode.map Dict.fromList


place : Decoder Place
place =
    Decode.map3 Place
        (Decode.field "x" Decode.float)
        (Decode.field "y" Decode.float)
        (Decode.field "scale" Decode.float)


decodeSettings : Decode.Value -> Settings
decodeSettings value =
    let
        first =
            Settings.init

        read name decoder default =
            Decode.decodeValue (Decode.field name decoder) value |> Result.withDefault default
    in
    { view = read "view" (named views) first.view
    , names = read "names" Decode.bool first.names
    , ships = read "ships" Decode.bool first.ships
    , routes = read "routes" Decode.bool first.routes
    , scanners = read "scanners" Decode.bool first.scanners
    , playerColors = read "playerColors" Decode.bool first.playerColors
    , scannerPercent = read "scannerPercent" (only (\percent -> percent >= 2 && percent <= 100) Decode.int) first.scannerPercent
    , minefields = read "minefields" Decode.bool first.minefields
    , minefieldsOf = read "minefieldsOf" (Choice.decoder (named relations)) first.minefieldsOf
    , idleOnly = read "idleOnly" Decode.bool first.idleOnly
    , designFilter = first.designFilter
    , designs = first.designs
    , classFilter = read "classFilter" Decode.bool first.classFilter
    , classes = read "classes" (Choice.decoder (named classes)) first.classes
    , mineralScale = read "mineralScale" (only (\amount -> List.member amount Settings.mineralScales) Decode.int) first.mineralScale
    , battleSpeed = read "battleSpeed" (only (\speed -> speed >= 1 && speed <= 5) Decode.int) first.battleSpeed
    , zipOrders = read "zipOrders" ZipOrders.decoder first.zipOrders
    , tiles = read "tiles" Tiles.decoder first.tiles
    , layout = read "layout" Layout.decoder first.layout
    , reports = read "reports" Report.decoder first.reports
    }


only : (a -> Bool) -> Decoder a -> Decoder a
only valid =
    Decode.andThen
        (\value ->
            if valid value then
                Decode.succeed value

            else
                Decode.fail "not a possible value"
        )



-- NAMES


views : List ( String, View )
views =
    [ ( "normal", Normal )
    , ( "surface", Surface )
    , ( "concentration", Concentration )
    , ( "value", Value )
    , ( "population", Population )
    , ( "noPlayers", NoPlayers )
    ]


relations : List ( String, Relation )
relations =
    [ ( "self", Self ), ( "friend", Friend ), ( "neutral", Neutral ), ( "enemy", Enemy ) ]


classes : List ( String, ShipClass )
classes =
    [ ( "colony", Colony )
    , ( "freighter", Freighter )
    , ( "scout", Scout )
    , ( "warship", Warship )
    , ( "utility", Utility )
    , ( "bomber", Bomber )
    , ( "miner", Miner )
    , ( "fuelTransport", FuelTransport )
    ]


{-| A value missing in the list is null, that is read as the first value of the setting. The tests check that none is.
-}
encodeNamed : List ( String, a ) -> a -> Encode.Value
encodeNamed names value =
    names
        |> List.filter (\( _, other ) -> other == value)
        |> List.head
        |> Maybe.map (Tuple.first >> Encode.string)
        |> Maybe.withDefault Encode.null


named : List ( String, a ) -> Decoder a
named names =
    Decode.string
        |> Decode.andThen
            (\name ->
                names
                    |> List.filter (\( other, _ ) -> other == name)
                    |> List.head
                    |> Maybe.map (Tuple.second >> Decode.succeed)
                    |> Maybe.withDefault (Decode.fail ("Unknown name: " ++ name))
            )
