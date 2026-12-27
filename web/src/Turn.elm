module Turn exposing
    ( Battle
    , Buildable
    , Cargo
    , CargoKind(..)
    , Changes
    , Condition
    , ConditionKind(..)
    , Cost
    , Course
    , Coverage
    , Design
    , Economy
    , Environment
    , Fleet
    , Forces
    , Goto(..)
    , Installations
    , Message
    , Minefield
    , Minerals
    , Orders
    , Packet
    , PacketTarget
    , Planet
    , PlanetId(..)
    , PlanetScanner
    , Player
    , Point
    , Product(..)
    , Production
    , QueueItem
    , Race
    , Range
    , Relation(..)
    , ResearchCost(..)
    , ResearchField
    , ResearchStatus
    , Salvage
    , Scanner
    , Score
    , SeenFleet
    , ShipClass(..)
    , Squadron
    , Starbase
    , Task(..)
    , Technology
    , Terraformed
    , Trader
    , Trait
    , TransportAction(..)
    , TransportOrder
    , Turn
    , Victory
    , Waypoint
    , Wormhole
    , apply
    , capacity
    , changes
    , courseTo
    , decoder
    , encodeQueueItem
    , nameIn
    , planetAt
    , planetWith
    , playerName
    , productName
    , queueItem
    , relation
    , schema
    )

{-| What the player knows this year, as described in engine/game/turn.go.
-}

import Dict exposing (Dict)
import Json.Decode as Decode exposing (Decoder)
import Json.Encode as Encode


type alias Turn =
    { id : String
    , game : String
    , year : Int
    , player : Int
    , race : Race
    , players : List Player
    , designs : List Design
    , planets : List Planet
    , fleets : List Fleet
    , minefields : List Minefield
    , packets : List Packet
    , salvages : List Salvage
    , wormholes : List Wormhole
    , traders : List Trader
    , scanners : List Scanner
    , messages : List Message
    , battles : List Battle
    , scores : List Score
    , victory : Victory
    , research : ResearchStatus
    , technologies : List Technology
    }


{-| `current` is the name of a field. `next` too, or "same" or "lowest". `percent` of the resources go to research,
before what the queues leave, and `budget` is what it should get next year.
-}
type alias ResearchStatus =
    { fields : List ResearchField
    , current : String
    , next : String
    , percent : Int
    , resources : Int
    , budget : Int
    , lastYear : Int
    , generalized : Bool
    , bleedingEdge : Bool
    }


{-| `needed` is what the next level still costs, Nothing at the last one. `years` is Nothing for ever.
-}
type alias ResearchField =
    { name : String
    , level : Int
    , needed : Maybe Int
    , years : Maybe Int
    }


{-| A part, a hull, or something for planets, with the levels that it needs in some fields. `useful` is for this race.
`research` is what the missing levels will cost: 0 when the player can use it now, and Nothing when the race never will.
`fuel` is what an engine uses at each warp, from 0, in percents.
-}
type alias Technology =
    { name : String
    , levels : Dict String Int
    , category : String
    , useful : Bool
    , research : Maybe Int
    , bleedingEdge : Bool
    , cost : Cost
    , mass : Int
    , stats : List { name : String, value : String }
    , texts : List String
    , warning : String
    , requirement : String
    , fuel : List Int
    , safeWarp : Int
    , coverage : List Coverage
    }


{-| What a number of defenses stop, from 0 to 1.
-}
type alias Coverage =
    { defenses : Int
    , standard : Float
    , smart : Float
    }


{-| Of a player, in a year. `rank` is only known this year. `met` has also the conditions that do not count in this game.
-}
type alias Score =
    { player : Int
    , year : Int
    , rank : Maybe Int
    , score : Int
    , resources : Int
    , planets : Int
    , starbases : Int
    , unarmedShips : Int
    , escortShips : Int
    , capitalShips : Int
    , techLevels : Int
    , met : List ConditionKind
    , winner : Bool
    }


{-| The winner must meet `needed` of the chosen conditions, after at least this number of years.
-}
type alias Victory =
    { conditions : List Condition
    , needed : Int
    , years : Int
    }


type alias Condition =
    { kind : ConditionKind
    , chosen : Bool
    , value : Int
    , fields : Int
    }


type ConditionKind
    = OwnPlanets
    | AttainTech
    | ExceedScore
    | ExceedSecond
    | HaveProduction
    | OwnCapitalShips
    | HighestScore


type alias Player =
    { id : Int
    , name : String
    , relation : Relation
    , dead : Bool
    }


{-| What the player decided about somebody.
-}
type Relation
    = Self
    | Friend
    | Neutral
    | Enemy


{-| A model of ship of the player.
-}
type alias Design =
    { id : Int
    , name : String
    }


{-| What a ship is for, according to its hull.
-}
type ShipClass
    = Colony
    | Freighter
    | Scout
    | Warship
    | Utility
    | Bomber
    | Miner
    | FuelTransport


{-| The ships of the same design in a fleet. `class` is Nothing when the player does not know the design.
-}
type alias Squadron =
    { design : Int
    , name : String
    , class : Maybe ShipClass
    , ships : Int
    }


{-| The race of the player. Gravity, temperature and radiation are where it can live, Nothing when it is immune.
`habitableOdds` is N when it can live on one planet of N, and 0 when it can live on all. `colonistsPerResource` is 0 for
the race whose resources depend on `energyDivisor`, and which has no factories and no mines. `expensiveFieldsStartAt` is
0 when they have no advance.
-}
type alias Race =
    { name : String
    , pluralName : String
    , gravity : Maybe Range
    , temperature : Maybe Range
    , radiation : Maybe Range
    , terraformsAtOnce : Bool
    , habitableOdds : Int
    , growth : Int
    , advantagePoints : Int
    , leftoverPoints : String
    , primaryTrait : Trait
    , lesserTraits : List Trait
    , colonistsPerResource : Int
    , energyDivisor : Int
    , factories : Maybe Installation
    , mines : Maybe Installation
    , cheapFactories : Bool
    , researchCosts : Dict String ResearchCost
    , expensiveFieldsStartAt : Int
    }


type alias Trait =
    { name : String, text : String }


{-| What 10 factories or mines make in a year, what one costs in resources, and how many 10,000 colonists operate.
-}
type alias Installation =
    { output : Int, cost : Int, operated : Int }


type ResearchCost
    = CostsExtra
    | CostsStandard
    | CostsLess


type alias Range =
    { low : Int, high : Int }


{-| From 0 to 100. The module Environment converts them to the units of the game.
-}
type alias Environment =
    { gravity : Int
    , temperature : Int
    , radiation : Int
    }


{-| In light-years. `y` grows towards the top of the map.
-}
type alias Point =
    { x : Int, y : Int }


{-| A battle of the last year that the player recorded. `planet` is nothing in space. `classes` are the ships of all
sides, without starbases.
-}
type alias Battle =
    { id : Int
    , position : Point
    , planet : Maybe PlanetId
    , sides : Int
    , ours : Forces
    , theirs : Forces
    , classes : List ( ShipClass, Int )
    }


{-| Those of the player in a battle, or those of all the others. `units` include the starbase.
-}
type alias Forces =
    { units : Int
    , dead : Int
    , starbase : Bool
    }


{-| `from` is nothing when the game sent it, and `to` when it was sent to everybody. The messages of the same `topic`
are filtered together.
-}
type alias Message =
    { text : String
    , from : Maybe Int
    , to : Maybe Int
    , goto : Maybe Goto
    , topic : Int
    , filtered : Bool
    }


{-| What a message is about. A fleet has its owner, then its number.
-}
type Goto
    = GotoPlanet PlanetId
    | GotoFleet Int Int
    | GotoPlace Point
    | GotoBattle Int Point
    | GotoBattles
    | GotoScores
    | GotoResearch
    | GotoTechnology String


type alias Course =
    { x : Float, y : Float }


{-| Counted from 0. Displayed as the number after it.
-}
type PlanetId
    = PlanetId Int


{-| `reported` is the year of what the player knows, and `mined` what their mines and fleets will extract until next
year.
-}
type alias Planet =
    { position : Point
    , id : PlanetId
    , name : String
    , owner : Maybe Int
    , reported : Maybe Int
    , homeworld : Bool
    , starbase : Bool
    , starbaseDesign : String
    , population : Int
    , value : Maybe Int
    , terraformed : Maybe Terraformed
    , environment : Maybe Environment
    , concentration : Maybe Minerals
    , surface : Maybe Minerals
    , mined : Maybe Minerals
    , installations : Maybe Installations
    , economy : Maybe Economy
    }


type alias Cost =
    { minerals : Minerals, resources : Int }


type alias Minerals =
    { ironium : Int
    , boranium : Int
    , germanium : Int
    }


{-| What a planet can become with the present technology of the player.
-}
type alias Terraformed =
    { value : Int
    , environment : Environment
    }


type alias Installations =
    { mines : Int
    , factories : Int
    , defenses : Int
    }


{-| What a planet of the player produces, and what it could. The maximums of installations are what the present
population can operate, and `coverage` is the share of the bombs that the defenses stop, from 0 to 1. `products` are
what the player can add to the queue.
-}
type alias Economy =
    { resources : Int
    , available : Int
    , maxPopulation : Int
    , orbital : Bool
    , operatingMines : Int
    , maxMines : Int
    , maxFactories : Int
    , maxDefenses : Int
    , coverage : Float
    , defenseType : String
    , scanner : Maybe PlanetScanner
    , starbase : Maybe Starbase
    , products : List Buildable
    , packets : Maybe PacketTarget
    , route : Maybe PlanetId
    , researchGetsLeftovers : Bool
    , queue : List Production
    }


{-| Of a planet of the player. The ranges are in light-years.
-}
type alias PlanetScanner =
    { name : String
    , normal : Int
    , penetrating : Int
    }


{-| One of the player. `dock` is the mass of the ships that it can build, in kT: 0 for none, nothing for any. `damage` is
in percent of the armor. `driver` is the warp of the mass driver, 0 without any, and `drivers` is true with two of them.
-}
type alias Starbase =
    { dock : Maybe Int
    , armor : Int
    , shields : Int
    , damage : Int
    , driver : Int
    , drivers : Bool
    }


type alias PacketTarget =
    { planet : PlanetId
    , warp : Int
    }


{-| `auto` is what is built each year, as much as possible up to `count`. `first` and `last` are the years, from 1 for
the next one, when the first and the last will be built: see `Format.schedule` for the others. `cost` is that of one,
and `percent` is how much of the first one is already paid.
-}
type alias Production =
    { product : Product
    , name : String
    , auto : Bool
    , count : Int
    , cost : Cost
    , percent : Int
    , first : Int
    , last : Int
    }


{-| Ships and starbases have the number of their design. The others have the name that the engine gives them.
-}
type Product
    = ShipDesign Int
    | StarbaseDesign Int
    | Structure String


{-| One line of a queue, as the player orders it.
-}
type alias QueueItem =
    { product : Product
    , auto : Bool
    , count : Int
    }


{-| `inLine` is the most that a line of the queue can have, and `limit` the most for the whole queue.
-}
type alias Buildable =
    { product : Product
    , auto : Bool
    , name : String
    , cost : Cost
    , inLine : Int
    , limit : Maybe Int
    }


{-| What the orders of the player change in the turn. A plan is the part of the economy that depends on them.
-}
type alias Changes =
    { plans : List ( PlanetId, Plan )
    , research : ResearchStatus
    }


type alias Plan =
    { available : Int
    , packets : Maybe PacketTarget
    , route : Maybe PlanetId
    , researchGetsLeftovers : Bool
    , queue : List Production
    }


{-| A busy fleet is one of the player that works where it is: mining, laying mines, patrolling, being scrapped.
-}
type alias Fleet =
    { position : Point
    , owner : Int
    , number : Int
    , name : String
    , ships : Int
    , composition : List Squadron
    , primary : Int
    , busy : Bool
    , cargo : Maybe Cargo
    , route : List Waypoint
    , orders : Maybe Orders
    , seen : Maybe SeenFleet
    }


type alias Cargo =
    { minerals : Minerals
    , colonists : Int
    , fuel : Int
    }


{-| `here` is the task where the fleet is now. `mines` and `sweeps` are per year.
-}
type alias Orders =
    { mass : Int
    , cloak : Int
    , battlePlan : String
    , repeat : Bool
    , here : Maybe Task
    , mines : Int
    , sweeps : Int
    , fuelCapacity : Int
    , cargoCapacity : Int
    , range : Maybe Int
    }


{-| `name` is what is there, empty in deep space. `years` is how long the flight from the previous waypoint lasts:
nothing for a stargate, or when the fleet does not move.
-}
type alias Waypoint =
    { position : Point
    , name : String
    , warp : Int
    , stargate : Bool
    , years : Maybe Int
    , fuel : Int
    , task : Maybe Task
    }


{-| Mines are laid during some years, or until another order. A patrol has a range in light-years, or none.
-}
type Task
    = Transport (List TransportOrder)
    | Colonize
    | RemoteMine
    | Merge
    | Scrap
    | LayMines (Maybe Int)
    | Patrol (Maybe Int)
    | Route
    | Transfer


{-| `amount` is in kT, in mg of fuel, or in percent.
-}
type alias TransportOrder =
    { cargo : CargoKind
    , action : TransportAction
    , amount : Int
    }


type CargoKind
    = Ironium
    | Boranium
    | Germanium
    | Colonists
    | Fuel


type TransportAction
    = LoadAll
    | UnloadAll
    | LoadExactly
    | UnloadExactly
    | FillTo
    | WaitFor
    | LoadDunnage
    | SetAmountTo
    | SetWaypointTo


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
    , warp : Int
    , destination : PlanetId
    , minerals : Minerals
    }


type alias Salvage =
    { position : Point
    , owner : Int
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


{-| Always to the turn that the server gave: the changes are complete.
-}
apply : Changes -> Turn -> Turn
apply new turn =
    let
        planned id present =
            case List.filter (Tuple.first >> (==) id) new.plans of
                ( _, plan ) :: _ ->
                    { present
                        | available = plan.available
                        , packets = plan.packets
                        , route = plan.route
                        , researchGetsLeftovers = plan.researchGetsLeftovers
                        , queue = plan.queue
                    }

                [] ->
                    present
    in
    { turn
        | research = new.research
        , planets = List.map (\one -> { one | economy = Maybe.map (planned one.id) one.economy }) turn.planets
    }


{-| Of something that a planet of the player builds.
-}
productName : PlanetId -> QueueItem -> Turn -> String
productName id item turn =
    planetWith id turn |> Maybe.andThen .economy |> Maybe.map (\present -> nameIn present item) |> Maybe.withDefault "Unknown"


{-| What is already in the queue may not be offered any more.
-}
nameIn : Economy -> QueueItem -> String
nameIn { products, queue } item =
    let
        nameFrom list =
            list |> List.filter (\one -> one.product == item.product && one.auto == item.auto) |> List.head |> Maybe.map .name
    in
    case nameFrom products of
        Just name ->
            name

        Nothing ->
            nameFrom queue |> Maybe.withDefault "Unknown"


planetAt : Point -> Turn -> Maybe Planet
planetAt place turn =
    turn.planets |> List.filter (.position >> (==) place) |> List.head


playerName : Turn -> Int -> String
playerName turn id =
    turn.players
        |> List.filter (\{ name } -> name /= "")
        |> List.filter (\other -> other.id == id)
        |> List.head
        |> Maybe.map .name
        |> Maybe.withDefault ("Player " ++ String.fromInt (id + 1))


planetWith : PlanetId -> Turn -> Maybe Planet
planetWith id turn =
    turn.planets |> List.filter (\other -> other.id == id) |> List.head


{-| How full a planet is, in percent, as in the original.
-}
capacity : Planet -> Economy -> Int
capacity { population } { maxPopulation } =
    if maxPopulation <= 0 then
        0

    else
        min 999 ((population * 100 + maxPopulation // 2) // maxPopulation)


{-| Nothing between a place and itself.
-}
courseTo : Point -> Point -> Maybe Course
courseTo to from =
    let
        ( dx, dy ) =
            ( toFloat (to.x - from.x), toFloat (to.y - from.y) )

        distance =
            sqrt (dx * dx + dy * dy)
    in
    if distance == 0 then
        Nothing

    else
        Just { x = dx / distance, y = dy / distance }


{-| Somebody the player never met is neutral, as in the game.
-}
relation : Turn -> Int -> Relation
relation turn id =
    turn.players
        |> List.filter (\other -> other.id == id)
        |> List.head
        |> Maybe.map .relation
        |> Maybe.withDefault Neutral



-- JSON


{-| Version of the JSON that this module reads: Schema in engine/game/turn.go.
-}
schema : Int
schema =
    20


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
        |> field "id" Decode.string
        |> field "game" Decode.string
        |> field "year" Decode.int
        |> field "player" Decode.int
        |> field "race" race
        |> field "players" (Decode.list player)
        |> field "designs" (Decode.list design)
        |> field "planets" (Decode.list planet)
        |> field "fleets" (Decode.list fleet)
        |> field "minefields" (Decode.list minefield)
        |> field "packets" (Decode.list packet)
        |> field "salvages" (Decode.list salvage)
        |> field "wormholes" (Decode.list wormhole)
        |> field "traders" (Decode.list trader)
        |> field "scanners" (Decode.list scanner)
        |> field "messages" (Decode.list message)
        |> field "battles" (Decode.list battle)
        |> field "scores" (Decode.list score)
        |> field "victory" victory
        |> field "research" research
        |> field "technologies" (Decode.list technology)


changes : Decoder Changes
changes =
    let
        plan =
            Decode.map5 Plan
                (Decode.field "available" Decode.int)
                (Decode.field "packets" (Decode.nullable packetTarget))
                (Decode.field "route" (Decode.nullable (Decode.map PlanetId Decode.int)))
                (Decode.field "researchGetsLeftovers" Decode.bool)
                (Decode.field "queue" (Decode.list production))
    in
    Decode.map2 Changes
        (Decode.field "planets" (Decode.list (Decode.map2 Tuple.pair (Decode.field "planet" (Decode.map PlanetId Decode.int)) plan)))
        (Decode.field "research" research)


research : Decoder ResearchStatus
research =
    Decode.succeed ResearchStatus
        |> field "fields" (Decode.list researchField)
        |> field "current" Decode.string
        |> field "next" Decode.string
        |> field "percent" Decode.int
        |> field "resources" Decode.int
        |> field "budget" Decode.int
        |> field "lastYear" Decode.int
        |> field "generalized" Decode.bool
        |> field "bleedingEdge" Decode.bool


researchField : Decoder ResearchField
researchField =
    Decode.map4 ResearchField
        (Decode.field "name" Decode.string)
        (Decode.field "level" Decode.int)
        (Decode.field "needed" (Decode.nullable Decode.int))
        (Decode.field "years" (Decode.nullable Decode.int))


technology : Decoder Technology
technology =
    let
        list item =
            Decode.nullable (Decode.list item) |> Decode.map (Maybe.withDefault [])
    in
    Decode.succeed Technology
        |> field "name" Decode.string
        |> field "levels" (Decode.dict Decode.int)
        |> field "category" Decode.string
        |> field "useful" Decode.bool
        |> field "research" (Decode.nullable Decode.int)
        |> field "bleedingEdge" Decode.bool
        |> field "cost" cost
        |> field "mass" Decode.int
        |> field "stats" (list (Decode.map2 (\name value -> { name = name, value = value }) (Decode.field "name" Decode.string) (Decode.field "value" Decode.string)))
        |> field "texts" (list Decode.string)
        |> field "warning" Decode.string
        |> field "requirement" Decode.string
        |> field "fuel" (list Decode.int)
        |> field "safeWarp" Decode.int
        |> field "coverage" (list (Decode.map3 Coverage (Decode.field "defenses" Decode.int) (Decode.field "standard" Decode.float) (Decode.field "smart" Decode.float)))


cost : Decoder Cost
cost =
    Decode.map2 Cost minerals (Decode.field "resources" Decode.int)


score : Decoder Score
score =
    Decode.succeed Score
        |> field "player" Decode.int
        |> field "year" Decode.int
        |> field "rank" (Decode.nullable Decode.int)
        |> field "score" Decode.int
        |> field "resources" Decode.int
        |> field "planets" Decode.int
        |> field "starbases" Decode.int
        |> field "unarmedShips" Decode.int
        |> field "escortShips" Decode.int
        |> field "capitalShips" Decode.int
        |> field "techLevels" Decode.int
        |> field "met" (Decode.list conditionKind)
        |> field "winner" Decode.bool


victory : Decoder Victory
victory =
    Decode.map3 Victory
        (Decode.field "conditions" (Decode.list condition))
        (Decode.field "needed" Decode.int)
        (Decode.field "years" Decode.int)


condition : Decoder Condition
condition =
    Decode.map4 Condition
        (Decode.field "kind" conditionKind)
        (Decode.field "chosen" Decode.bool)
        (Decode.field "value" Decode.int)
        (Decode.field "fields" Decode.int)


conditionKind : Decoder ConditionKind
conditionKind =
    Decode.string
        |> Decode.andThen
            (\kind ->
                case kind of
                    "planets" ->
                        Decode.succeed OwnPlanets

                    "tech" ->
                        Decode.succeed AttainTech

                    "score" ->
                        Decode.succeed ExceedScore

                    "second" ->
                        Decode.succeed ExceedSecond

                    "production" ->
                        Decode.succeed HaveProduction

                    "capitalShips" ->
                        Decode.succeed OwnCapitalShips

                    "highest" ->
                        Decode.succeed HighestScore

                    _ ->
                        Decode.fail ("Unknown victory condition: " ++ kind)
            )


player : Decoder Player
player =
    Decode.map4 Player
        (Decode.field "id" Decode.int)
        (Decode.field "name" Decode.string)
        (Decode.field "relation" (Decode.andThen relationNamed Decode.string))
        (Decode.field "dead" Decode.bool)


relationNamed : String -> Decoder Relation
relationNamed name =
    case name of
        "self" ->
            Decode.succeed Self

        "friend" ->
            Decode.succeed Friend

        "neutral" ->
            Decode.succeed Neutral

        "enemy" ->
            Decode.succeed Enemy

        _ ->
            Decode.fail ("Unknown relation: " ++ name)


race : Decoder Race
race =
    Decode.succeed Race
        |> field "name" Decode.string
        |> field "pluralName" Decode.string
        |> field "gravity" (Decode.nullable range)
        |> field "temperature" (Decode.nullable range)
        |> field "radiation" (Decode.nullable range)
        |> field "terraformsAtOnce" Decode.bool
        |> field "habitableOdds" Decode.int
        |> field "growth" Decode.int
        |> field "advantagePoints" Decode.int
        |> field "leftoverPoints" Decode.string
        |> field "primaryTrait" trait
        |> field "lesserTraits" (Decode.list trait)
        |> field "colonistsPerResource" Decode.int
        |> field "energyDivisor" Decode.int
        |> field "factories" (Decode.nullable installation)
        |> field "mines" (Decode.nullable installation)
        |> field "cheapFactories" Decode.bool
        |> field "researchCosts" (Decode.dict researchCost)
        |> field "expensiveFieldsStartAt" Decode.int


trait : Decoder Trait
trait =
    Decode.map2 Trait
        (Decode.field "name" Decode.string)
        (Decode.field "text" Decode.string)


installation : Decoder Installation
installation =
    Decode.map3 Installation
        (Decode.field "output" Decode.int)
        (Decode.field "cost" Decode.int)
        (Decode.field "operated" Decode.int)


researchCost : Decoder ResearchCost
researchCost =
    Decode.string
        |> Decode.andThen
            (\level ->
                case level of
                    "extra" ->
                        Decode.succeed CostsExtra

                    "standard" ->
                        Decode.succeed CostsStandard

                    "less" ->
                        Decode.succeed CostsLess

                    _ ->
                        Decode.fail ("Unknown research cost: " ++ level)
            )


range : Decoder Range
range =
    Decode.map2 Range
        (Decode.field "low" Decode.int)
        (Decode.field "high" Decode.int)


environment : Decoder Environment
environment =
    Decode.map3 Environment
        (Decode.field "gravity" Decode.int)
        (Decode.field "temperature" Decode.int)
        (Decode.field "radiation" Decode.int)


planet : Decoder Planet
planet =
    Decode.succeed Planet
        |> with point
        |> field "id" (Decode.map PlanetId Decode.int)
        |> field "name" Decode.string
        |> field "owner" (Decode.nullable Decode.int)
        |> field "reported" (Decode.nullable Decode.int)
        |> field "homeworld" Decode.bool
        |> field "starbase" Decode.bool
        |> field "starbaseDesign" Decode.string
        |> field "population" Decode.int
        |> field "value" (Decode.nullable Decode.int)
        |> field "terraformed" (Decode.nullable terraformed)
        |> field "environment" (Decode.nullable environment)
        |> field "concentration" (Decode.nullable minerals)
        |> field "surface" (Decode.nullable minerals)
        |> field "mined" (Decode.nullable minerals)
        |> field "installations" (Decode.nullable installations)
        |> field "economy" (Decode.nullable economy)


economy : Decoder Economy
economy =
    Decode.succeed Economy
        |> field "resources" Decode.int
        |> field "available" Decode.int
        |> field "maxPopulation" Decode.int
        |> field "orbital" Decode.bool
        |> field "operatingMines" Decode.int
        |> field "maxMines" Decode.int
        |> field "maxFactories" Decode.int
        |> field "maxDefenses" Decode.int
        |> field "coverage" Decode.float
        |> field "defenseType" Decode.string
        |> field "scanner" (Decode.nullable planetScanner)
        |> field "starbase" (Decode.nullable starbase)
        |> field "products" (Decode.list buildable)
        |> field "packets" (Decode.nullable packetTarget)
        |> field "route" (Decode.nullable (Decode.map PlanetId Decode.int))
        |> field "researchGetsLeftovers" Decode.bool
        |> field "queue" (Decode.list production)


planetScanner : Decoder PlanetScanner
planetScanner =
    Decode.map3 PlanetScanner
        (Decode.field "name" Decode.string)
        (Decode.field "normal" Decode.int)
        (Decode.field "penetrating" Decode.int)


starbase : Decoder Starbase
starbase =
    Decode.map6 Starbase
        (Decode.field "dock" (Decode.nullable Decode.int))
        (Decode.field "armor" Decode.int)
        (Decode.field "shields" Decode.int)
        (Decode.field "damage" Decode.int)
        (Decode.field "driver" Decode.int)
        (Decode.field "drivers" Decode.bool)


packetTarget : Decoder PacketTarget
packetTarget =
    Decode.map2 PacketTarget
        (Decode.field "planet" (Decode.map PlanetId Decode.int))
        (Decode.field "warp" Decode.int)


production : Decoder Production
production =
    Decode.map8 Production
        product
        (Decode.field "name" Decode.string)
        (Decode.field "auto" Decode.bool)
        (Decode.field "count" Decode.int)
        (Decode.field "cost" cost)
        (Decode.field "percent" Decode.int)
        (Decode.field "first" Decode.int)
        (Decode.field "last" Decode.int)


buildable : Decoder Buildable
buildable =
    Decode.map6 Buildable
        product
        (Decode.field "auto" Decode.bool)
        (Decode.field "name" Decode.string)
        (Decode.field "cost" cost)
        (Decode.field "inLine" Decode.int)
        (Decode.field "limit" (Decode.nullable Decode.int))


queueItem : Decoder QueueItem
queueItem =
    Decode.map3 QueueItem
        product
        (Decode.field "auto" Decode.bool)
        (Decode.field "count" Decode.int)


product : Decoder Product
product =
    Decode.map2
        (\kind number ->
            case kind of
                "ship" ->
                    ShipDesign number

                "starbase" ->
                    StarbaseDesign number

                _ ->
                    Structure kind
        )
        (Decode.field "kind" Decode.string)
        (Decode.field "design" Decode.int)


encodeQueueItem : QueueItem -> Encode.Value
encodeQueueItem item =
    let
        ( kind, number ) =
            case item.product of
                ShipDesign id ->
                    ( "ship", id )

                StarbaseDesign id ->
                    ( "starbase", id )

                Structure name ->
                    ( name, 0 )
    in
    Encode.object
        [ ( "kind", Encode.string kind )
        , ( "design", Encode.int number )
        , ( "auto", Encode.bool item.auto )
        , ( "count", Encode.int item.count )
        ]


terraformed : Decoder Terraformed
terraformed =
    Decode.map2 Terraformed
        (Decode.field "value" Decode.int)
        (Decode.field "environment" environment)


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
        |> field "composition" (Decode.list squadron)
        |> field "primary" Decode.int
        |> field "busy" Decode.bool
        |> field "cargo" (Decode.nullable cargo)
        |> field "route" (Decode.list waypoint)
        |> field "orders" (Decode.nullable orders)
        |> field "seen" (Decode.nullable seenFleet)


design : Decoder Design
design =
    Decode.map2 Design
        (Decode.field "id" Decode.int)
        (Decode.field "name" Decode.string)


squadron : Decoder Squadron
squadron =
    Decode.map4 Squadron
        (Decode.field "design" Decode.int)
        (Decode.field "name" Decode.string)
        (Decode.field "class" (Decode.nullable (Decode.andThen classNamed Decode.string)))
        (Decode.field "ships" Decode.int)


classNamed : String -> Decoder ShipClass
classNamed name =
    case name of
        "colony" ->
            Decode.succeed Colony

        "freighter" ->
            Decode.succeed Freighter

        "scout" ->
            Decode.succeed Scout

        "warship" ->
            Decode.succeed Warship

        "utility" ->
            Decode.succeed Utility

        "bomber" ->
            Decode.succeed Bomber

        "miner" ->
            Decode.succeed Miner

        "fuelTransport" ->
            Decode.succeed FuelTransport

        _ ->
            Decode.fail ("Unknown class of ships: " ++ name)


cargo : Decoder Cargo
cargo =
    Decode.map3 Cargo
        minerals
        (Decode.field "colonists" Decode.int)
        (Decode.field "fuel" Decode.int)


message : Decoder Message
message =
    Decode.map6 Message
        (Decode.field "text" Decode.string)
        (Decode.field "from" (Decode.nullable Decode.int))
        (Decode.field "to" (Decode.nullable Decode.int))
        (Decode.field "goto" (Decode.nullable goto))
        (Decode.field "topic" Decode.int)
        (Decode.field "filtered" Decode.bool)


battle : Decoder Battle
battle =
    Decode.map7 Battle
        (Decode.field "id" Decode.int)
        point
        (Decode.field "planet" (Decode.nullable (Decode.map PlanetId Decode.int)))
        (Decode.field "sides" Decode.int)
        (Decode.field "ours" forces)
        (Decode.field "theirs" forces)
        (Decode.field "classes" (Decode.list (Decode.map2 Tuple.pair (Decode.field "class" (Decode.andThen classNamed Decode.string)) (Decode.field "ships" Decode.int))))


forces : Decoder Forces
forces =
    Decode.map3 Forces
        (Decode.field "units" Decode.int)
        (Decode.field "dead" Decode.int)
        (Decode.field "starbase" Decode.bool)


goto : Decoder Goto
goto =
    Decode.field "kind" Decode.string
        |> Decode.andThen
            (\kind ->
                case kind of
                    "planet" ->
                        Decode.map (PlanetId >> GotoPlanet) (Decode.field "number" Decode.int)

                    "fleet" ->
                        Decode.map2 GotoFleet (Decode.field "owner" Decode.int) (Decode.field "number" Decode.int)

                    "place" ->
                        Decode.map GotoPlace point

                    "battle" ->
                        Decode.map2 GotoBattle (Decode.field "number" Decode.int) point

                    "battles" ->
                        Decode.succeed GotoBattles

                    "scores" ->
                        Decode.succeed GotoScores

                    "research" ->
                        Decode.succeed GotoResearch

                    "technology" ->
                        Decode.map GotoTechnology (Decode.field "name" Decode.string)

                    _ ->
                        Decode.fail ("Unknown goto: " ++ kind)
            )


waypoint : Decoder Waypoint
waypoint =
    Decode.map7 Waypoint
        point
        (Decode.field "name" Decode.string)
        (Decode.field "warp" Decode.int)
        (Decode.field "stargate" Decode.bool)
        (Decode.field "years" (Decode.nullable Decode.int))
        (Decode.field "fuel" Decode.int)
        (Decode.field "task" (Decode.nullable task))


orders : Decoder Orders
orders =
    Decode.succeed Orders
        |> field "mass" Decode.int
        |> field "cloak" Decode.int
        |> field "battlePlan" Decode.string
        |> field "repeat" Decode.bool
        |> field "here" (Decode.nullable task)
        |> field "mines" Decode.int
        |> field "sweeps" Decode.int
        |> field "fuelCapacity" Decode.int
        |> field "cargoCapacity" Decode.int
        |> field "range" (Decode.nullable Decode.int)


task : Decoder Task
task =
    Decode.field "kind" Decode.string
        |> Decode.andThen
            (\kind ->
                case kind of
                    "transport" ->
                        Decode.map Transport (Decode.field "transports" (Decode.list transportOrder))

                    "colonize" ->
                        Decode.succeed Colonize

                    "remoteMine" ->
                        Decode.succeed RemoteMine

                    "merge" ->
                        Decode.succeed Merge

                    "scrap" ->
                        Decode.succeed Scrap

                    "layMines" ->
                        Decode.map LayMines (Decode.field "years" (Decode.nullable Decode.int))

                    "patrol" ->
                        Decode.map Patrol (Decode.field "range" (Decode.nullable Decode.int))

                    "route" ->
                        Decode.succeed Route

                    "transfer" ->
                        Decode.succeed Transfer

                    _ ->
                        Decode.fail ("Unknown task: " ++ kind)
            )


transportOrder : Decoder TransportOrder
transportOrder =
    Decode.map3 TransportOrder
        (Decode.field "cargo"
            (named "cargo"
                [ ( "ironium", Ironium ), ( "boranium", Boranium ), ( "germanium", Germanium ), ( "colonists", Colonists ), ( "fuel", Fuel ) ]
            )
        )
        (Decode.field "action"
            (named "action"
                [ ( "loadAll", LoadAll )
                , ( "unloadAll", UnloadAll )
                , ( "loadExactly", LoadExactly )
                , ( "unloadExactly", UnloadExactly )
                , ( "fillTo", FillTo )
                , ( "waitFor", WaitFor )
                , ( "loadDunnage", LoadDunnage )
                , ( "setAmountTo", SetAmountTo )
                , ( "setWaypointTo", SetWaypointTo )
                ]
            )
        )
        (Decode.field "amount" Decode.int)


named : String -> List ( String, a ) -> Decoder a
named what values =
    Decode.string
        |> Decode.andThen
            (\name ->
                case values |> List.filter (\( key, _ ) -> key == name) |> List.head of
                    Just ( _, value ) ->
                        Decode.succeed value

                    Nothing ->
                        Decode.fail ("Unknown " ++ what ++ ": " ++ name)
            )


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
    Decode.map5 Packet
        point
        (Decode.field "owner" Decode.int)
        (Decode.field "warp" Decode.int)
        (Decode.field "destination" (Decode.map PlanetId Decode.int))
        (Decode.field "minerals" minerals)


salvage : Decoder Salvage
salvage =
    Decode.map3 Salvage
        point
        (Decode.field "owner" Decode.int)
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
