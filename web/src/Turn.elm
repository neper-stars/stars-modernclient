module Turn exposing
    ( Cargo
    , Course
    , Fleet
    , Installations
    , Minefield
    , Minerals
    , Packet
    , Planet
    , PlanetId(..)
    , Player
    , Point
    , Salvage
    , Scanner
    , SeenFleet
    , Trader
    , Turn
    , Waypoint
    , Wormhole
    , decoder
    , playerName
    )

{-| What the player knows this year, as described in engine/game/turn.go.
-}

import Json.Decode as Decode exposing (Decoder)


type alias Turn =
    { game : String
    , year : Int
    , player : Int
    , players : List Player
    , planets : List Planet
    , fleets : List Fleet
    , minefields : List Minefield
    , packets : List Packet
    , salvages : List Salvage
    , wormholes : List Wormhole
    , traders : List Trader
    , scanners : List Scanner
    }


type alias Player =
    { id : Int
    , name : String
    }


{-| In light-years. `y` grows towards the top of the map.
-}
type alias Point =
    { x : Int, y : Int }


type alias Course =
    { x : Float, y : Float }


{-| Counted from 0. Displayed as the number after it.
-}
type PlanetId
    = PlanetId Int


type alias Planet =
    { position : Point
    , id : PlanetId
    , name : String
    , owner : Maybe Int
    , homeworld : Bool
    , starbase : Bool
    , population : Int
    , value : Maybe Int
    , concentration : Maybe Minerals
    , surface : Maybe Minerals
    , installations : Maybe Installations
    }


type alias Minerals =
    { ironium : Int
    , boranium : Int
    , germanium : Int
    }


type alias Installations =
    { mines : Int
    , factories : Int
    , defenses : Int
    }


type alias Fleet =
    { position : Point
    , owner : Int
    , number : Int
    , name : String
    , ships : Int
    , cargo : Maybe Cargo
    , route : List Waypoint
    , seen : Maybe SeenFleet
    }


type alias Cargo =
    { minerals : Minerals
    , colonists : Int
    , fuel : Int
    }


type alias Waypoint =
    { position : Point
    , warp : Int
    }


type alias SeenFleet =
    { mass : Int
    , warp : Int
    , course : Maybe Course
    }


type alias Minefield =
    { position : Point
    , owner : Int
    , radius : Int
    }


type alias Packet =
    { position : Point
    , owner : Int
    }


type alias Salvage =
    { position : Point
    , minerals : Minerals
    }


type alias Wormhole =
    { position : Point
    , destination : Maybe Point
    }


type alias Trader =
    { position : Point
    , warp : Int
    , course : Maybe Course
    }


type alias Scanner =
    { position : Point
    , range : Int
    , penetrating : Int
    }


playerName : Turn -> Int -> String
playerName turn id =
    turn.players
        |> List.filter (\{ name } -> name /= "")
        |> List.filter (\other -> other.id == id)
        |> List.head
        |> Maybe.map .name
        |> Maybe.withDefault ("Player " ++ String.fromInt (id + 1))



-- JSON


{-| Version of the JSON that this module reads: Schema in engine/game/turn.go.
-}
schema : Int
schema =
    2


decoder : Decoder Turn
decoder =
    Decode.field "schema" Decode.int
        |> Decode.andThen
            (\version ->
                if version == schema then
                    turnDecoder

                else
                    Decode.fail
                        ("The engine gives version "
                            ++ String.fromInt version
                            ++ " of the data, and the interface reads version "
                            ++ String.fromInt schema
                        )
            )


turnDecoder : Decoder Turn
turnDecoder =
    Decode.succeed Turn
        |> field "game" Decode.string
        |> field "year" Decode.int
        |> field "player" Decode.int
        |> field "players" (Decode.list player)
        |> field "planets" (Decode.list planet)
        |> field "fleets" (Decode.list fleet)
        |> field "minefields" (Decode.list minefield)
        |> field "packets" (Decode.list packet)
        |> field "salvages" (Decode.list salvage)
        |> field "wormholes" (Decode.list wormhole)
        |> field "traders" (Decode.list trader)
        |> field "scanners" (Decode.list scanner)


player : Decoder Player
player =
    Decode.map2 Player
        (Decode.field "id" Decode.int)
        (Decode.field "name" Decode.string)


planet : Decoder Planet
planet =
    Decode.succeed Planet
        |> with point
        |> field "id" (Decode.map PlanetId Decode.int)
        |> field "name" Decode.string
        |> field "owner" (Decode.nullable Decode.int)
        |> field "homeworld" Decode.bool
        |> field "starbase" Decode.bool
        |> field "population" Decode.int
        |> field "value" (Decode.nullable Decode.int)
        |> field "concentration" (Decode.nullable minerals)
        |> field "surface" (Decode.nullable minerals)
        |> field "installations" (Decode.nullable installations)


installations : Decoder Installations
installations =
    Decode.map3 Installations
        (Decode.field "mines" Decode.int)
        (Decode.field "factories" Decode.int)
        (Decode.field "defenses" Decode.int)


fleet : Decoder Fleet
fleet =
    Decode.succeed Fleet
        |> with point
        |> field "owner" Decode.int
        |> field "number" Decode.int
        |> field "name" Decode.string
        |> field "ships" Decode.int
        |> field "cargo" (Decode.nullable cargo)
        |> field "route" (Decode.list waypoint)
        |> field "seen" (Decode.nullable seenFleet)


cargo : Decoder Cargo
cargo =
    Decode.map3 Cargo
        minerals
        (Decode.field "colonists" Decode.int)
        (Decode.field "fuel" Decode.int)


waypoint : Decoder Waypoint
waypoint =
    Decode.map2 Waypoint
        point
        (Decode.field "warp" Decode.int)


seenFleet : Decoder SeenFleet
seenFleet =
    Decode.map3 SeenFleet
        (Decode.field "mass" Decode.int)
        (Decode.field "warp" Decode.int)
        (Decode.field "course" (Decode.nullable course))


minefield : Decoder Minefield
minefield =
    Decode.map3 Minefield
        point
        (Decode.field "owner" Decode.int)
        (Decode.field "radius" Decode.int)


packet : Decoder Packet
packet =
    Decode.map2 Packet
        point
        (Decode.field "owner" Decode.int)


salvage : Decoder Salvage
salvage =
    Decode.map2 Salvage
        point
        (Decode.field "minerals" minerals)


wormhole : Decoder Wormhole
wormhole =
    Decode.map2 Wormhole
        point
        (Decode.field "destination" (Decode.nullable point))


trader : Decoder Trader
trader =
    Decode.map3 Trader
        point
        (Decode.field "warp" Decode.int)
        (Decode.field "course" (Decode.nullable course))


scanner : Decoder Scanner
scanner =
    Decode.map3 Scanner
        point
        (Decode.field "range" Decode.int)
        (Decode.field "penetrating" Decode.int)


point : Decoder Point
point =
    Decode.map2 Point
        (Decode.field "x" Decode.int)
        (Decode.field "y" Decode.int)


course : Decoder Course
course =
    Decode.map2 Course
        (Decode.field "x" Decode.float)
        (Decode.field "y" Decode.float)


minerals : Decoder Minerals
minerals =
    Decode.map3 Minerals
        (Decode.field "ironium" Decode.int)
        (Decode.field "boranium" Decode.int)
        (Decode.field "germanium" Decode.int)


field : String -> Decoder a -> Decoder (a -> b) -> Decoder b
field name value =
    with (Decode.field name value)


with : Decoder a -> Decoder (a -> b) -> Decoder b
with =
    Decode.map2 (|>)
