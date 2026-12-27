module Settings.Storage exposing (decode, encode)

{-| The settings as JSON, to find them again next time.

What cannot be read gets its first value, alone: the settings of an older or newer version of the client are still
good for the rest.

-}

import Choice
import Json.Decode as Decode exposing (Decoder)
import Json.Encode as Encode
import Settings exposing (Settings, View(..))
import Turn exposing (Relation(..), ShipClass(..))


encode : Settings -> Encode.Value
encode settings =
    Encode.object
        [ ( "view", encodeNamed views settings.view )
        , ( "names", Encode.bool settings.names )
        , ( "ships", Encode.bool settings.ships )
        , ( "routes", Encode.bool settings.routes )
        , ( "scanners", Encode.bool settings.scanners )
        , ( "scannerPercent", Encode.int settings.scannerPercent )
        , ( "minefields", Encode.bool settings.minefields )
        , ( "minefieldsOf", Choice.encode (encodeNamed relations) settings.minefieldsOf )
        , ( "idleOnly", Encode.bool settings.idleOnly )
        , ( "designsOf", Encode.string settings.designsOf )
        , ( "designFilter", Encode.bool settings.designFilter )
        , ( "designs", Choice.encode Encode.int settings.designs )
        , ( "classFilter", Encode.bool settings.classFilter )
        , ( "classes", Choice.encode (encodeNamed classes) settings.classes )
        , ( "mineralScale", Encode.int settings.mineralScale )
        ]


decode : Decode.Value -> Settings
decode value =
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
    , scannerPercent = read "scannerPercent" (only (\percent -> percent >= 2 && percent <= 100) Decode.int) first.scannerPercent
    , minefields = read "minefields" Decode.bool first.minefields
    , minefieldsOf = read "minefieldsOf" (Choice.decoder (named relations)) first.minefieldsOf
    , idleOnly = read "idleOnly" Decode.bool first.idleOnly
    , designsOf = read "designsOf" Decode.string first.designsOf
    , designFilter = read "designFilter" Decode.bool first.designFilter
    , designs = read "designs" (Choice.decoder Decode.int) first.designs
    , classFilter = read "classFilter" Decode.bool first.classFilter
    , classes = read "classes" (Choice.decoder (named classes)) first.classes
    , mineralScale = read "mineralScale" (only (\amount -> List.member amount Settings.mineralScales) Decode.int) first.mineralScale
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
