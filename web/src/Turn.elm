module Turn exposing (Fleet, Planet, PlanetId(..), Turn, decoder)

{-| What the player knows this year, as given by the engine (engine/turn.go).
-}

import Json.Decode as Decode exposing (Decoder)


type alias Turn =
    { game : String
    , year : Int
    , player : Int
    , planets : List Planet
    , fleets : List Fleet
    }


{-| Counted from 0 as in the files. The game shows the number after it.
-}
type PlanetId
    = PlanetId Int


type alias Planet =
    { id : PlanetId
    , name : String
    , x : Int
    , y : Int
    , owner : Maybe Int
    }


type alias Fleet =
    { owner : Int
    , number : Int
    , x : Int
    , y : Int
    , ships : Int
    }


{-| Version of the JSON that this module reads: Schema in engine/turn.go.
-}
schema : Int
schema =
    1


decoder : Decoder Turn
decoder =
    Decode.field "schema" Decode.int
        |> Decode.andThen
            (\version ->
                if version == schema then
                    turn

                else
                    Decode.fail
                        ("The engine gives version "
                            ++ String.fromInt version
                            ++ " of the data, and the interface reads version "
                            ++ String.fromInt schema
                        )
            )


turn : Decoder Turn
turn =
    Decode.map5 Turn
        (Decode.field "game" Decode.string)
        (Decode.field "year" Decode.int)
        (Decode.field "player" Decode.int)
        (Decode.field "planets" (Decode.list planet))
        (Decode.field "fleets" (Decode.list fleet))


planet : Decoder Planet
planet =
    Decode.map5 Planet
        (Decode.field "id" (Decode.map PlanetId Decode.int))
        (Decode.field "name" Decode.string)
        (Decode.field "x" Decode.int)
        (Decode.field "y" Decode.int)
        (Decode.field "owner" (Decode.nullable Decode.int))


fleet : Decoder Fleet
fleet =
    Decode.map5 Fleet
        (Decode.field "owner" Decode.int)
        (Decode.field "number" Decode.int)
        (Decode.field "x" Decode.int)
        (Decode.field "y" Decode.int)
        (Decode.field "ships" Decode.int)
