module StorageTest exposing (suite)

import Choice
import Expect
import Json.Decode as Decode
import Json.Encode as Encode
import Settings exposing (Settings, View(..))
import Settings.Storage as Storage
import Test exposing (Test, describe, test)
import Turn exposing (Relation(..), ShipClass(..))


{-| Through text, as in the browser.
-}
saved : Settings -> Settings
saved settings =
    Storage.encode settings |> Encode.encode 0 |> read


read : String -> Settings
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
                        , scannerPercent = 35
                        , minefields = False
                        , minefieldsOf = Choice.none |> Choice.flip Friend
                        , idleOnly = True
                        , designsOf = "Minefield01"
                        , designFilter = True
                        , designs = Choice.all |> Choice.flip 3
                        , classFilter = True
                        , classes = Choice.none |> Choice.flip Bomber
                        , mineralScale = 100
                        }
                in
                saved settings |> Expect.equal settings
        , test "every view, relation and class has a name" <|
            \() ->
                List.map (\view -> { first | view = view }) [ Normal, Surface, Concentration, Value, Population, NoPlayers ]
                    ++ List.map (\relation -> { first | minefieldsOf = Choice.flip relation Choice.all }) [ Self, Friend, Neutral, Enemy ]
                    ++ List.map (\class -> { first | classes = Choice.flip class Choice.none }) [ Colony, Freighter, Scout, Warship, Utility, Bomber, Miner, FuelTransport ]
                    |> List.filter (\settings -> saved settings /= settings)
                    |> Expect.equal []
        , test "nothing saved, or something else" <|
            \() ->
                [ "null", "[1]", "\"text\"", "{}" ]
                    |> List.map read
                    |> Expect.equal (List.repeat 4 first)
        , test "a wrong value does not lose the others" <|
            \() ->
                read """{"names": false, "view": "hologram", "scannerPercent": 0, "mineralScale": 3, "classes": {"only": ["scout", "sorcerer"]}, "ships": 1}"""
                    |> Expect.equal { first | names = False }
        , test "the designs are only those of their game" <|
            \() ->
                let
                    chosen =
                        first |> Settings.forGame "Barefoot" |> Settings.chooseDesigns [ 0, 1 ] (Choice.flip 1)
                in
                [ chosen |> saved |> Settings.forGame "Barefoot", chosen |> saved |> Settings.forGame "Other" ]
                    |> List.map (\settings -> ( settings.designFilter, Choice.has 1 settings.designs ))
                    |> Expect.equal [ ( True, True ), ( False, False ) ]
        ]
