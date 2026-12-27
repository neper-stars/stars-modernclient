module Order exposing (Leg, Order(..), PlanetSettings, Research, RouteOrder, decoder, describe, encode, encodeRoute, replaces, routeOrder, submission)

{-| What the player decides, as described in engine/game/orders.go. Orders say what the player wants, and not what
changes: the last one for the same subject is enough.
-}

import Format
import Json.Decode as Decode exposing (Decoder)
import Json.Encode as Encode
import Orders
import Turn exposing (Cargo, PacketTarget, PlanetId(..), QueueItem, Target, Task, Turn)


type Order
    = ChangeResearch Research
    | ChangeSettings PlanetSettings
    | ChangeQueue PlanetId (List QueueItem)
    | ChangeRoute RouteOrder
    | TransferCargo CargoTransfer


{-| `load` is what the fleet takes, negative for what it gives.
-}
type alias CargoTransfer =
    { fleet : Int
    , with : Target
    , load : Cargo
    }


{-| The whole route of a fleet of the player, and its task where it is.
-}
type alias RouteOrder =
    { fleet : Int
    , here : Maybe Task
    , legs : List Leg
    , repeat : Bool
    }


type alias Leg =
    { to : Target
    , warp : Int
    , stargate : Bool
    , task : Maybe Task
    }


{-| `next` can also be "same" or "lowest".
-}
type alias Research =
    { percent : Int
    , current : String
    , next : String
    }


type alias PlanetSettings =
    { planet : PlanetId
    , researchGetsLeftovers : Bool
    , route : Maybe PlanetId
    , packets : Maybe PacketTarget
    }


{-| Whether the first one makes the second one useless.
-}
replaces : Order -> Order -> Bool
replaces new old =
    case ( new, old ) of
        ( ChangeResearch _, ChangeResearch _ ) ->
            True

        ( ChangeSettings a, ChangeSettings b ) ->
            a.planet == b.planet

        ( ChangeQueue a _, ChangeQueue b _ ) ->
            a == b

        ( ChangeRoute a, ChangeRoute b ) ->
            a.fleet == b.fleet

        _ ->
            False


{-| For the player: what it is about, then the details.
-}
describe : Turn -> Order -> ( String, List String )
describe turn order =
    let
        name id =
            Turn.planetWith id turn |> Maybe.map .name |> Maybe.withDefault "Unknown"

        -- A later order can have merged it with another one
        fleetName number =
            Turn.fleetWith { owner = turn.player, number = number } turn |> Maybe.map .name |> Maybe.withDefault ("Fleet #" ++ String.fromInt (number + 1))
    in
    case order of
        ChangeResearch { percent, current, next } ->
            ( "Research"
            , [ "Currently Researching: " ++ Format.field current
              , "Next field to research: " ++ Format.field next
              , "Resources budgeted for research: " ++ String.fromInt percent ++ "%"
              ]
            )

        ChangeSettings settings ->
            ( name settings.planet
            , [ "Contribute only leftover resources to research: "
                    ++ (if settings.researchGetsLeftovers then
                            "Yes"

                        else
                            "No"
                       )
              , "Route to: " ++ (settings.route |> Maybe.map name |> Maybe.withDefault "none")
              , "Destination: " ++ (settings.packets |> Maybe.map (\{ planet, warp } -> name planet ++ " Warp " ++ String.fromInt warp) |> Maybe.withDefault "none")
              ]
            )

        ChangeQueue id items ->
            ( "Production Queue for " ++ name id
            , if List.isEmpty items then
                [ "--- Queue is Empty ---" ]

              else
                List.map (\item -> Format.production { name = Turn.productName id item turn, auto = item.auto, count = item.count }) items
            )

        ChangeRoute { fleet, here, legs, repeat } ->
            let
                present =
                    Turn.fleetWith { owner = turn.player, number = fleet } turn

                -- The turn has the names, once the orders are done
                names =
                    present |> Maybe.map .route |> Maybe.withDefault []

                named to =
                    names |> List.filter (.to >> (==) to) |> List.head |> Maybe.map Format.waypoint |> Maybe.withDefault (Format.space to.position)

                line where_ speed task =
                    where_ ++ speed ++ (task |> Maybe.map (Orders.describe >> (++) " - ") |> Maybe.withDefault "")
            in
            ( fleetName fleet
            , List.concat
                [ here |> Maybe.map (Orders.describe >> List.singleton) |> Maybe.withDefault []
                , List.map (\leg -> line (named leg.to) (", " ++ Orders.warpFactor leg) leg.task) legs
                , if repeat then
                    [ "Repeat Orders" ]

                  else
                    []
                ]
            )

        TransferCargo { fleet, with, load } ->
            let
                other =
                    if with.kind == Turn.ToPlanet then
                        name (PlanetId with.number)

                    else
                        fleetName with.number

                line ( cargo, amount, unit ) =
                    if amount == 0 then
                        Nothing

                    else
                        Just
                            (Orders.cargoName cargo
                                ++ ": "
                                ++ Format.number (abs amount)
                                ++ unit
                                ++ (if amount > 0 then
                                        " <- " ++ other

                                    else
                                        " -> " ++ other
                                   )
                            )
            in
            ( fleetName fleet
            , "Cargo Transfer"
                :: List.filterMap line
                    [ ( Turn.Fuel, load.fuel, "mg" )
                    , ( Turn.Ironium, load.minerals.ironium, "kT" )
                    , ( Turn.Boranium, load.minerals.boranium, "kT" )
                    , ( Turn.Germanium, load.minerals.germanium, "kT" )
                    , ( Turn.Colonists, load.colonists // 100, "kT" )
                    ]
            )



-- JSON


submission : List Order -> Encode.Value
submission orders =
    Encode.object [ ( "schema", Encode.int Turn.schema ), ( "orders", Encode.list encode orders ) ]


encode : Order -> Encode.Value
encode order =
    let
        nullable encoder =
            Maybe.map encoder >> Maybe.withDefault Encode.null
    in
    case order of
        ChangeResearch { percent, current, next } ->
            Encode.object
                [ ( "research"
                  , Encode.object [ ( "percent", Encode.int percent ), ( "current", Encode.string current ), ( "next", Encode.string next ) ]
                  )
                ]

        ChangeSettings { planet, researchGetsLeftovers, route, packets } ->
            Encode.object
                [ ( "settings"
                  , Encode.object
                        [ ( "planet", planetId planet )
                        , ( "researchGetsLeftovers", Encode.bool researchGetsLeftovers )
                        , ( "route", nullable planetId route )
                        , ( "packets", nullable (\to -> Encode.object [ ( "planet", planetId to.planet ), ( "warp", Encode.int to.warp ) ]) packets )
                        ]
                  )
                ]

        ChangeQueue planet items ->
            Encode.object
                [ ( "production", Encode.object [ ( "planet", planetId planet ), ( "items", Encode.list Turn.encodeQueueItem items ) ] ) ]

        ChangeRoute new ->
            Encode.object [ ( "route", encodeRoute new ) ]

        TransferCargo { fleet, with, load } ->
            Encode.object
                [ ( "transfer", Encode.object [ ( "fleet", Encode.int fleet ), ( "with", Turn.encodeTarget with ), ( "load", Turn.encodeCargo load ) ] ) ]


encodeRoute : RouteOrder -> Encode.Value
encodeRoute { fleet, here, legs, repeat } =
    let
        task =
            Maybe.map Turn.encodeTask >> Maybe.withDefault Encode.null

        leg one =
            Encode.object
                [ ( "to", Turn.encodeTarget one.to )
                , ( "warp", Encode.int one.warp )
                , ( "stargate", Encode.bool one.stargate )
                , ( "task", task one.task )
                ]
    in
    Encode.object
        [ ( "fleet", Encode.int fleet )
        , ( "here", task here )
        , ( "legs", Encode.list leg legs )
        , ( "repeat", Encode.bool repeat )
        ]


planetId : PlanetId -> Encode.Value
planetId (PlanetId id) =
    Encode.int id


decoder : Decoder Order
decoder =
    let
        planet =
            Decode.field "planet" (Decode.map PlanetId Decode.int)
    in
    Decode.oneOf
        [ Decode.field "research"
            (Decode.map3 Research
                (Decode.field "percent" Decode.int)
                (Decode.field "current" Decode.string)
                (Decode.field "next" Decode.string)
            )
            |> Decode.map ChangeResearch
        , Decode.field "settings"
            (Decode.map4 PlanetSettings
                planet
                (Decode.field "researchGetsLeftovers" Decode.bool)
                (Decode.field "route" (Decode.nullable (Decode.map PlanetId Decode.int)))
                (Decode.field "packets" (Decode.nullable (Decode.map2 PacketTarget planet (Decode.field "warp" Decode.int))))
            )
            |> Decode.map ChangeSettings
        , Decode.field "production" (Decode.map2 ChangeQueue planet (Decode.field "items" (Decode.list Turn.queueItem)))
        , Decode.field "route" routeOrder |> Decode.map ChangeRoute
        , Decode.field "transfer"
            (Decode.map3 CargoTransfer (Decode.field "fleet" Decode.int) (Decode.field "with" Turn.target) (Decode.field "load" Turn.cargo))
            |> Decode.map TransferCargo
        ]


routeOrder : Decoder RouteOrder
routeOrder =
    let
        leg =
            Decode.map4 Leg
                (Decode.field "to" Turn.target)
                (Decode.field "warp" Decode.int)
                (Decode.field "stargate" Decode.bool)
                (Decode.field "task" (Decode.nullable Turn.task))
    in
    Decode.map4 RouteOrder
        (Decode.field "fleet" Decode.int)
        (Decode.field "here" (Decode.nullable Turn.task))
        (Decode.field "legs" (Decode.list leg))
        (Decode.field "repeat" Decode.bool)
