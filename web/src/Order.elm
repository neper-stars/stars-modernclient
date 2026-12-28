module Order exposing (Leg, Letter, Order(..), PlanetSettings, Research, RouteOrder, changesFleets, decoder, deletesBattlePlan, describeAll, encode, encodeRoute, isOfFleet, replaces, replacesInPlace, routeOrder, submission, takesBack)

{-| What the player decides, as described in engine/game/orders.go. Orders say what the player wants, and not what
changes: the last one for the same subject is enough.
-}

import Format
import Json.Decode as Decode exposing (Decoder)
import Json.Encode as Encode
import Map.Object as Object
import Orders
import Strategies
import Turn exposing (Blueprint, Cargo, Minerals, PacketTarget, PlanetId(..), QueueItem, Relation(..), Relationship, Strategy, Target, Task, Turn)


type Order
    = ChangeResearch Research
    | ChangeColonies { researchGetsLeftovers : Bool, items : List QueueItem }
    | ChangeSettings PlanetSettings
    | ChangeQueue PlanetId (List QueueItem)
    | ChangeRoute RouteOrder
    | TransferCargo CargoTransfer
    | GiveMinerals { planet : PlanetId, to : Target, minerals : Minerals }
    | RenameFleet { fleet : Int, name : String }
    | MoveShips { from : Int, to : Int, ships : List { design : Int, ships : Int } }
    | MergeFleets { into : Int, fleets : List Int }
    | ChangeDesign { id : DesignId, plan : Blueprint }
    | DeleteDesign DesignId
    | ChangeBattlePlan { id : Int, strategy : Strategy }
    | DeleteBattlePlan Int
    | UseBattlePlan { fleet : Int, plan : Int }
    | ChangeRelation Relationship
    | SendMessage Letter
    | Detonate { minefield : Int, detonating : Bool }


{-| Ships and starbases have their own numbers.
-}
type alias DesignId =
    { starbase : Bool
    , number : Int
    }


{-| A message to another player, or to all of them. `reply` is the place in the turn of the one that it answers. Without
text, there is no message any more.
-}
type alias Letter =
    { id : Int
    , to : Maybe Int
    , reply : Maybe Int
    , text : String
    }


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


{-| Whether the first one makes the second one useless. It is never so for designs: what was ordered in between, like a
queue, can need the older one.
-}
replaces : Order -> Order -> Bool
replaces new old =
    case ( new, old ) of
        ( ChangeResearch _, ChangeResearch _ ) ->
            True

        ( ChangeColonies _, ChangeColonies _ ) ->
            True

        ( ChangeSettings a, ChangeSettings b ) ->
            a.planet == b.planet

        ( ChangeQueue a _, ChangeQueue b _ ) ->
            a == b

        ( ChangeRoute a, ChangeRoute b ) ->
            a.fleet == b.fleet

        ( RenameFleet a, RenameFleet b ) ->
            a.fleet == b.fleet

        ( UseBattlePlan a, UseBattlePlan b ) ->
            a.fleet == b.fleet

        ( ChangeRelation a, ChangeRelation b ) ->
            a.player == b.player

        ( SendMessage a, SendMessage b ) ->
            a.id == b.id

        ( Detonate a, Detonate b ) ->
            a.minefield == b.minefield

        _ ->
            False


{-| Whether the first one does the same as the second one, at its place: a fleet that uses a new battle plan needs it before.
-}
replacesInPlace : Order -> Order -> Bool
replacesInPlace new old =
    case ( new, old ) of
        ( ChangeBattlePlan a, ChangeBattlePlan b ) ->
            a.id == b.id

        _ ->
            False


{-| Whether it is only there to remove the older ones that it replaces.
-}
takesBack : Order -> Bool
takesBack order =
    case order of
        SendMessage { text } ->
            String.isEmpty text

        _ ->
            False


isOfFleet : Order -> Bool
isOfFleet order =
    case order of
        ChangeRoute _ ->
            True

        RenameFleet _ ->
            True

        UseBattlePlan _ ->
            True

        _ ->
            False


{-| After it, a number can be the one of another fleet, and new ones have the route that they found.
-}
changesFleets : Order -> Bool
changesFleets order =
    case order of
        MoveShips _ ->
            True

        MergeFleets _ ->
            True

        -- Its ships are destroyed
        DeleteDesign _ ->
            True

        _ ->
            False


deletesBattlePlan : Order -> Bool
deletesBattlePlan order =
    case order of
        DeleteBattlePlan _ ->
            True

        _ ->
            False


{-| For the player: what each one is about, then the details. `received` is the turn without the orders: it has the names
of the designs and the battle plans that they delete.
-}
describeAll : { received : Turn, turn : Turn } -> List Order -> List ( String, List String )
describeAll { received, turn } orders =
    let
        ofTurn id =
            (if id.starbase then
                received.starbaseDesigns

             else
                received.designs
            )
                |> List.filter (\design -> design.id == id.number)
                |> List.head
                |> Maybe.map .name
                |> Maybe.withDefault "Unknown"

        planOfTurn id =
            received.battlePlans |> List.filter (.id >> (==) id) |> List.head |> Maybe.map (.strategy >> .name) |> Maybe.withDefault "Unknown"

        latest ofReceived names id =
            names |> List.filter (Tuple.first >> (==) id) |> List.head |> Maybe.map Tuple.second |> Maybe.withDefault (ofReceived id)

        -- With the latest name of each design and battle plan
        step order { designs, plans, done } =
            let
                next =
                    { designs = designs, plans = plans, done = describe { design = latest ofTurn designs, plan = latest planOfTurn plans } turn order :: done }
            in
            case order of
                ChangeDesign { id, plan } ->
                    { next | designs = ( id, plan.name ) :: designs }

                ChangeBattlePlan { id, strategy } ->
                    { next | plans = ( id, strategy.name ) :: plans }

                _ ->
                    next
    in
    List.foldl step { designs = [], plans = [], done = [] } orders |> .done |> List.reverse


describe : { design : DesignId -> String, plan : Int -> String } -> Turn -> Order -> ( String, List String )
describe nameOf turn order =
    let
        name id =
            Turn.planetWith id turn |> Maybe.map .name |> Maybe.withDefault "Unknown"

        fleetName number =
            nameOfFleet { owner = turn.player, number = number }

        -- A later order can have merged it with another one
        nameOfFleet id =
            Turn.fleetWith id turn |> Maybe.map .name |> Maybe.withDefault ("Fleet #" ++ String.fromInt (id.number + 1))

        cargoLines other load =
            "Cargo Transfer"
                :: List.filterMap (cargoLine other)
                    [ ( Turn.Fuel, load.fuel, "mg" )
                    , ( Turn.Ironium, load.minerals.ironium, "kT" )
                    , ( Turn.Boranium, load.minerals.boranium, "kT" )
                    , ( Turn.Germanium, load.minerals.germanium, "kT" )
                    , ( Turn.Colonists, load.colonists // 100, "kT" )
                    ]
    in
    case order of
        ChangeResearch { percent, current, next } ->
            ( "Research"
            , [ "Currently Researching: " ++ Format.field current
              , "Next field to research: " ++ Format.field next
              , "Resources budgeted for research: " ++ String.fromInt percent ++ "%"
              ]
            )

        ChangeColonies { researchGetsLeftovers, items } ->
            let
                -- Any planet has the name of what is automatic
                itemName item =
                    turn.planets
                        |> List.filterMap .economy
                        |> List.map (\economy -> Turn.nameIn economy item)
                        |> List.filter ((/=) "Unknown")
                        |> List.head
                        |> Maybe.withDefault "Unknown"
            in
            ( "Default production template"
            , Format.leftovers researchGetsLeftovers
                :: (if List.isEmpty items then
                        [ "<No Auto Build Orders>" ]

                    else
                        List.map (\item -> Format.production { name = itemName item, auto = item.auto, count = item.count }) items
                   )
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
                isIt one =
                    one.owner == with.owner && one.number == with.number

                inSpace toObject =
                    List.filter isIt >> List.head >> Maybe.map (toObject >> Object.name turn) >> Maybe.withDefault "Unknown"

                other =
                    case with.kind of
                        Turn.ToPlanet ->
                            name (PlanetId with.number)

                        Turn.ToSpace ->
                            "Deep Space"

                        Turn.ToPacket ->
                            inSpace Object.Packet turn.packets

                        Turn.ToSalvage ->
                            inSpace Object.Salvage turn.salvages

                        _ ->
                            nameOfFleet { owner = with.owner, number = with.number }
            in
            ( fleetName fleet, cargoLines other load )

        GiveMinerals { planet, to, minerals } ->
            ( name planet
            , cargoLines (nameOfFleet { owner = to.owner, number = to.number })
                { minerals = { ironium = -minerals.ironium, boranium = -minerals.boranium, germanium = -minerals.germanium }, colonists = 0, fuel = 0 }
            )

        RenameFleet new ->
            ( fleetName new.fleet, [ "New Name: " ++ new.name ] )

        MoveShips { from, to, ships } ->
            ( fleetName from
            , "Ship Transfer"
                :: List.map (\moved -> Turn.designName moved.design turn ++ ": " ++ String.fromInt moved.ships ++ " -> " ++ fleetName to) ships
            )

        MergeFleets { into, fleets } ->
            ( fleetName into
            , [ "Merge Fleets: " ++ String.join ", " (List.map (\number -> "#" ++ String.fromInt (number + 1)) fleets) ]
            )

        ChangeDesign { plan } ->
            ( plan.name
            , plan.hull :: (plan.slots |> List.filter (\{ count } -> count > 0) |> List.map (\{ part, count } -> String.fromInt count ++ " " ++ part))
            )

        DeleteDesign id ->
            ( nameOf.design id, [ "Delete Design" ] )

        ChangeBattlePlan { strategy } ->
            ( "Battle Plan: " ++ strategy.name, Strategies.describe turn strategy )

        DeleteBattlePlan id ->
            ( "Battle Plan: " ++ nameOf.plan id, [ "Delete" ] )

        UseBattlePlan { fleet, plan } ->
            ( fleetName fleet, [ "Battle Plan: " ++ nameOf.plan plan ] )

        Detonate { minefield, detonating } ->
            ( "Mine Field #" ++ String.fromInt (minefield + 1)
            , [ "Detonate Mine Field Next Year: "
                    ++ (if detonating then
                            "Yes"

                        else
                            "No"
                       )
              ]
            )

        ChangeRelation { player, relation } ->
            ( "Player Relations"
            , [ Turn.playerName turn player
                    ++ ": "
                    ++ (case relation of
                            Friend ->
                                "Friend"

                            Enemy ->
                                "Enemy"

                            _ ->
                                "Neutral"
                       )
              ]
            )

        SendMessage { to, text } ->
            ( "Send Messages", [ "To: " ++ (to |> Maybe.map (Turn.playerName turn) |> Maybe.withDefault "Everybody"), text ] )


{-| What the giver of the orders takes, or gives when it is negative.
-}
cargoLine : String -> ( Turn.CargoKind, Int, String ) -> Maybe String
cargoLine other ( cargo, amount, unit ) =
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

        ChangeColonies { researchGetsLeftovers, items } ->
            Encode.object
                [ ( "colonies"
                  , Encode.object [ ( "researchGetsLeftovers", Encode.bool researchGetsLeftovers ), ( "items", Encode.list Turn.encodeQueueItem items ) ]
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

        GiveMinerals { planet, to, minerals } ->
            Encode.object
                [ ( "gift", Encode.object [ ( "planet", planetId planet ), ( "to", Turn.encodeTarget to ), ( "minerals", Turn.encodeMinerals minerals ) ] ) ]

        RenameFleet { fleet, name } ->
            Encode.object [ ( "rename", Encode.object [ ( "fleet", Encode.int fleet ), ( "name", Encode.string name ) ] ) ]

        MoveShips { from, to, ships } ->
            let
                moved one =
                    Encode.object [ ( "design", Encode.int one.design ), ( "ships", Encode.int one.ships ) ]
            in
            Encode.object
                [ ( "ships", Encode.object [ ( "from", Encode.int from ), ( "to", Encode.int to ), ( "ships", Encode.list moved ships ) ] ) ]

        MergeFleets { into, fleets } ->
            Encode.object [ ( "merge", Encode.object [ ( "into", Encode.int into ), ( "fleets", Encode.list Encode.int fleets ) ] ) ]

        ChangeDesign { id, plan } ->
            Encode.object [ ( "design", Encode.object (encodeDesignId id ++ Turn.encodeBlueprint plan) ) ]

        DeleteDesign id ->
            Encode.object [ ( "deleteDesign", Encode.object (encodeDesignId id) ) ]

        ChangeBattlePlan { id, strategy } ->
            Encode.object [ ( "battlePlan", Encode.object (( "id", Encode.int id ) :: Turn.encodeStrategy strategy) ) ]

        DeleteBattlePlan id ->
            Encode.object [ ( "deleteBattlePlan", Encode.int id ) ]

        UseBattlePlan { fleet, plan } ->
            Encode.object [ ( "useBattlePlan", Encode.object [ ( "fleet", Encode.int fleet ), ( "plan", Encode.int plan ) ] ) ]

        Detonate { minefield, detonating } ->
            Encode.object [ ( "detonate", Encode.object [ ( "minefield", Encode.int minefield ), ( "detonating", Encode.bool detonating ) ] ) ]

        ChangeRelation new ->
            Encode.object [ ( "relation", Turn.encodeRelationship new ) ]

        SendMessage { id, to, reply, text } ->
            Encode.object
                [ ( "message"
                  , Encode.object
                        [ ( "id", Encode.int id )
                        , ( "to", nullable Encode.int to )
                        , ( "reply", nullable Encode.int reply )
                        , ( "text", Encode.string text )
                        ]
                  )
                ]


encodeDesignId : DesignId -> List ( String, Encode.Value )
encodeDesignId { starbase, number } =
    [ ( "starbase", Encode.bool starbase ), ( "number", Encode.int number ) ]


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

        designId =
            Decode.map2 DesignId (Decode.field "starbase" Decode.bool) (Decode.field "number" Decode.int)
    in
    Decode.oneOf
        [ Decode.field "research"
            (Decode.map3 Research
                (Decode.field "percent" Decode.int)
                (Decode.field "current" Decode.string)
                (Decode.field "next" Decode.string)
            )
            |> Decode.map ChangeResearch
        , Decode.field "colonies"
            (Decode.map2 (\leftovers items -> ChangeColonies { researchGetsLeftovers = leftovers, items = items })
                (Decode.field "researchGetsLeftovers" Decode.bool)
                (Decode.field "items" (Decode.list Turn.queueItem))
            )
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
        , Decode.field "gift"
            (Decode.map3 (\from to minerals -> GiveMinerals { planet = from, to = to, minerals = minerals })
                planet
                (Decode.field "to" Turn.target)
                (Decode.field "minerals" Turn.minerals)
            )
        , Decode.field "rename"
            (Decode.map2 (\fleet name -> RenameFleet { fleet = fleet, name = name }) (Decode.field "fleet" Decode.int) (Decode.field "name" Decode.string))
        , Decode.field "ships"
            (Decode.map3 (\from to ships -> MoveShips { from = from, to = to, ships = ships })
                (Decode.field "from" Decode.int)
                (Decode.field "to" Decode.int)
                (Decode.field "ships"
                    (Decode.list
                        (Decode.map2 (\design ships -> { design = design, ships = ships }) (Decode.field "design" Decode.int) (Decode.field "ships" Decode.int))
                    )
                )
            )
        , Decode.field "merge"
            (Decode.map2 (\into fleets -> MergeFleets { into = into, fleets = fleets })
                (Decode.field "into" Decode.int)
                (Decode.field "fleets" (Decode.list Decode.int))
            )
        , Decode.field "design" (Decode.map2 (\id plan -> ChangeDesign { id = id, plan = plan }) designId Turn.blueprint)
        , Decode.field "deleteDesign" (Decode.map DeleteDesign designId)
        , Decode.field "battlePlan"
            (Decode.map2 (\id strategy -> ChangeBattlePlan { id = id, strategy = strategy }) (Decode.field "id" Decode.int) Turn.strategy)
        , Decode.field "deleteBattlePlan" (Decode.map DeleteBattlePlan Decode.int)
        , Decode.field "relation" (Decode.map ChangeRelation Turn.relationship)
        , Decode.field "detonate"
            (Decode.map2 (\number detonating -> Detonate { minefield = number, detonating = detonating }) (Decode.field "minefield" Decode.int) (Decode.field "detonating" Decode.bool))
        , Decode.field "message"
            (Decode.map4 Letter
                (Decode.field "id" Decode.int)
                (Decode.field "to" (Decode.nullable Decode.int))
                (Decode.field "reply" (Decode.nullable Decode.int))
                (Decode.field "text" Decode.string)
            )
            |> Decode.map SendMessage
        , Decode.field "useBattlePlan"
            (Decode.map2 (\fleet plan -> UseBattlePlan { fleet = fleet, plan = plan }) (Decode.field "fleet" Decode.int) (Decode.field "plan" Decode.int))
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
