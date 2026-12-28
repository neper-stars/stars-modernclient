module Turn exposing
    ( Area
    , Attack
    , Battle
    , BattlePhase
    , BattlePlan
    , BattlePlanRules
    , Blueprint
    , Buildable
    , Cargo
    , CargoKind(..)
    , Changes
    , Colonies
    , Condition
    , ConditionKind(..)
    , Cost
    , Course
    , Coverage
    , Deflected(..)
    , Design
    , DesignRules
    , DesignScanner
    , Economy
    , Environment
    , Fitting
    , Fleet
    , Foes(..)
    , Forces
    , GateTrouble(..)
    , Goto(..)
    , Hull
    , Installations
    , Jettisoned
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
    , Prey(..)
    , Product(..)
    , Production
    , QueueItem
    , Race
    , Range
    , Relation(..)
    , Relationship
    , ResearchCost(..)
    , ResearchField
    , ResearchStatus
    , Salvage
    , Scanner
    , Score
    , SeenFleet
    , ShipClass(..)
    , Shot
    , Slot
    , Squadron
    , Square
    , Starbase
    , Strategy
    , Tactic(..)
    , Target
    , TargetKind(..)
    , Task(..)
    , Technology
    , Terraformed
    , Token
    , TokenState
    , Trader
    , Trait
    , TransportAction(..)
    , TransportOrder
    , Turn
    , Victory
    , Waypoint
    , Weapon(..)
    , Wormhole
    , apply
    , battlePlanName
    , blueprint
    , capacity
    , cargo
    , changes
    , courseTo
    , decoder
    , design
    , designName
    , encodeBlueprint
    , encodeCargo
    , encodeMinerals
    , encodeQueueItem
    , encodeRelationship
    , encodeStrategy
    , encodeTarget
    , encodeTask
    , encodeTransport
    , fleetWith
    , minerals
    , nameIn
    , ownerName
    , planetAt
    , planetWith
    , playerName
    , productName
    , queueItem
    , relation
    , relationship
    , schema
    , strategy
    , target
    , task
    , transportOrder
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
    , diplomacy : Diplomacy
    , designs : List Design
    , starbaseDesigns : List Design
    , otherDesigns : List Design
    , designRules : DesignRules
    , battlePlans : List BattlePlan
    , battlePlanRules : BattlePlanRules
    , planets : List Planet
    , fleets : List Fleet
    , minefields : List Minefield
    , packets : List Packet
    , salvages : List Salvage
    , jettisoned : List Jettisoned
    , wormholes : List Wormhole
    , traders : List Trader
    , scanners : List Scanner
    , messages : List Message
    , battles : List Battle
    , scores : List Score
    , victory : Victory
    , parameters : Parameters
    , research : ResearchStatus
    , colonies : Colonies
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
`fuel` is what an engine uses at each warp, from 0, in percents. `hull` and `part`, the name of its kind, are for what
makes a design.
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
    , hull : Maybe Hull
    , part : Maybe String
    }


{-| `dock` is the mass of the ships that a starbase builds: 0 for none, and Nothing without limit. `refuses` are the names
of parts, with what the game says about them. It is empty when the game does not propose them.
-}
type alias Hull =
    { starbase : Bool
    , slots : List Slot
    , hold : Maybe Area
    , dock : Maybe Int
    , refuses : Dict String String
    }


{-| `x` and `y` are on the schematic, in halves of the side of a slot. A `required` one must be full.
-}
type alias Slot =
    { x : Int
    , y : Int
    , kinds : List String
    , count : Int
    , required : Bool
    }


type alias Area =
    { x : Int
    , y : Int
    , width : Int
    , height : Int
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


{-| What was chosen when the game was created, with the names of the original.
-}
type alias Parameters =
    { universeSize : String
    , density : String
    , playerPositions : String
    , maximumMinerals : Bool
    , slowerTech : Bool
    , acceleratedPlay : Bool
    , noRandomEvents : Bool
    , computersAllied : Bool
    , publicScores : Bool
    , galaxyClumping : Bool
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
    , singular : String
    , dead : Bool
    }


{-| The relations are with all the other players of the game. The player cannot change them when they are `fixed`.
`longestMessage` is 0 when they cannot write to the others. The end of a line counts for two characters.
-}
type alias Diplomacy =
    { relations : List Relationship
    , fixed : Bool
    , longestMessage : Int
    }


type alias Relationship =
    { player : Int
    , relation : Relation
    }


{-| What the player decided about somebody.
-}
type Relation
    = Self
    | Friend
    | Neutral
    | Enemy


{-| A model of ship or starbase. `slots` is Nothing when the player only knows the hull of somebody's. `moves` is in quarters
of a square. `received` is for the ships that somebody gave, and the player can neither change nor delete a `permanent` one.
-}
type alias Design =
    { id : Int
    , owner : Int
    , name : String
    , hull : String
    , picture : Int
    , slots : Maybe (List Fitting)
    , cost : Cost
    , mass : Int
    , fuelCapacity : Int
    , cargoCapacity : Int
    , armor : Int
    , shields : Int
    , rating : Int
    , cloak : Int
    , jamming : Int
    , initiative : Int
    , moves : Int
    , scanner : Maybe DesignScanner
    , robots : Int
    , colonizes : Bool
    , maxPopulation : Int
    , existing : Int
    , built : Int
    , received : Bool
    , permanent : Bool
    }


{-| `cloaks` is how much of the cloak of the others still works against it, in percent.
-}
type alias DesignScanner =
    { normal : Int
    , penetrating : Int
    , cloaks : Int
    }


{-| What the player chooses in the designer. The slots are those of the hull.
-}
type alias Blueprint =
    { name : String
    , hull : String
    , picture : Int
    , slots : List Fitting
    }


{-| The `count` of an empty slot is 0.
-}
type alias Fitting =
    { part : String
    , count : Int
    }


{-| How many designs the player can have. Their numbers are below that.
-}
type alias DesignRules =
    { ships : Int
    , starbases : Int
    , nameLength : Int
    , pictures : Int
    }


{-| What the fleets that use it do in a battle. The permanent one has always the same name, and the player cannot delete it.
-}
type alias BattlePlan =
    { id : Int
    , permanent : Bool
    , strategy : Strategy
    }


type alias Strategy =
    { name : String
    , primary : Prey
    , secondary : Prey
    , tactic : Tactic
    , attack : Foes
    , dumpCargo : Bool
    }


{-| What the ships shoot at.
-}
type Prey
    = NoPrey
    | AnyPrey
    | Starbases
    | ArmedShips
    | BombersFreighters
    | UnarmedShips
    | FuelTransports
    | Freighters


type Tactic
    = Disengage
    | DisengageIfChallenged
    | MinimizeDamageToSelf
    | MaximizeNetDamage
    | MaximizeDamageRatio
    | MaximizeDamage


{-| `OnePlayer` has their ID.
-}
type Foes
    = Nobody
    | Enemies
    | NeutralsAndEnemies
    | Everyone
    | OnePlayer Int


{-| `most` is how many plans the player can have, and `foes` the players that a plan can attack. Without any, everyone is an
enemy.
-}
type alias BattlePlanRules =
    { most : Int
    , nameLength : Int
    , foes : List Int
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
`damaged` is the percentage of the ships that are, and `damage` what each lost, in 1/500 of its armor.
-}
type alias Squadron =
    { design : Int
    , name : String
    , class : Maybe ShipClass
    , ships : Int
    , damaged : Int
    , damage : Int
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
sides, without starbases. `tokens` are all that fought, before the first one of the `phases`.
-}
type alias Battle =
    { id : Int
    , position : Point
    , planet : Maybe PlanetId
    , sides : Int
    , ours : Forces
    , theirs : Forces
    , classes : List ( ShipClass, Int )
    , tokens : List Token
    , phases : List BattlePhase
    }


{-| What moves on the battle board: the ships of a fleet with the same `design`, or a starbase. `moves` is how far it goes
in a round, in quarters of a square, and `toLeave` how many squares it still has to fly when it disengages.
-}
type alias Token =
    { owner : Int
    , design : Int
    , starbase : Bool
    , name : String
    , hull : String
    , class : Maybe ShipClass
    , square : Square
    , initiative : Int
    , moves : Int
    , jamming : Int
    , primary : Prey
    , secondary : Prey
    , tactic : Tactic
    , toLeave : Int
    , state : TokenState
    }


{-| Of the battle board, from 0. `y` grows towards the bottom.
-}
type alias Square =
    { x : Int, y : Int }


{-| What is left of a token: nothing without `ships`. `damage` is the percentage of the armor that each of the `damaged`
ships lost.
-}
type alias TokenState =
    { ships : Int
    , armor : Int
    , shields : Int
    , damaged : Int
    , damage : Int
    }


{-| What one token does. Tokens are named by their place in the list. `square` is Nothing when it leaves the battle.
`changes` are the tokens that are not as they were before, after the attack.
-}
type alias BattlePhase =
    { round : Int
    , token : Int
    , square : Maybe Square
    , tactic : Tactic
    , toLeave : Int
    , attack : Maybe Attack
    , changes : List ( Int, TokenState )
    }


{-| `target` is the first one, and the numbers are for all of them. `killed` are ships.
-}
type alias Attack =
    { target : Int
    , shields : Int
    , armor : Int
    , killed : Int
    , deflected : Deflected
    , shots : List Shot
    }


{-| How many torpedoes missed.
-}
type Deflected
    = NoneDeflected
    | SomeDeflected
    | AllDeflected


{-| What a token receives. `hit` is False when no torpedo went through, and `kills` True when it destroys a ship.
-}
type alias Shot =
    { token : Int
    , weapon : Weapon
    , hit : Bool
    , kills : Bool
    }


type Weapon
    = Beam
    | StrongBeam
    | Torpedo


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
    | GotoDesigns
    | GotoRelations
    | GotoTechnology String


type alias Course =
    { x : Float, y : Float }


{-| Counted from 0. Displayed as the number after it.
-}
type PlanetId
    = PlanetId Int


{-| `reported` is the year of what the player knows, and `mined` what their mines and fleets will extract until next
year. `maxPopulation` is for the colonists of the player, and 0 when the planet was never scanned.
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
    , starbaseId : Maybe Int
    , population : Int
    , maxPopulation : Int
    , defensesSeen : Maybe Int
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


{-| What a planet can become with the present technology of the player. `alone` is its value when only one factor changes.
-}
type alias Terraformed =
    { value : Int
    , environment : Environment
    , alone : Environment
    }


type alias Installations =
    { mines : Int
    , factories : Int
    , defenses : Int
    }


{-| What a planet of the player produces, and what it could. The maximums of installations are what the present
population can operate, `mostMines` and `mostFactories` are for a full planet, and `coverage` is the share of the bombs that the defenses stop, from 0 to 1. `products` are
what the player can add to the queue.
-}
type alias Economy =
    { resources : Int
    , growth : Int
    , available : Int
    , orbital : Bool
    , operatingMines : Int
    , maxMines : Int
    , maxFactories : Int
    , maxDefenses : Int
    , mostMines : Int
    , mostFactories : Int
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


{-| What the orders of the player change in the turn: the planets and the fleets that are not as they were, or new. `gone`
are the numbers of the fleets of the player that do not exist any more.
-}
type alias Changes =
    { planets : List Planet
    , fleets : List Fleet
    , gone : List Int
    , designs : List Design
    , starbaseDesigns : List Design
    , battlePlans : List BattlePlan
    , relations : List Relationship
    , research : ResearchStatus
    , colonies : Colonies
    , packets : List Packet
    , salvages : List Salvage
    , jettisoned : List Jettisoned
    , minefields : List Minefield
    }


{-| What the planets that the player will colonize start with. `items` are automatic.
-}
type alias Colonies =
    { researchGetsLeftovers : Bool
    , items : List QueueItem
    , mostItems : Int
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
    , battlePlan : Int
    , repeat : Bool
    , here : Maybe Task
    , mines : Int
    , sweeps : Int
    , fuelCapacity : Int
    , cargoCapacity : Int
    , range : Maybe Int
    }


{-| `name` is what is there, empty in deep space. `years` is how long the flight from the previous waypoint lasts:
nothing when the fleet does not move, or when `gate` tells why it could not go through a stargate.
-}
type alias Waypoint =
    { position : Point
    , name : String
    , to : Target
    , warp : Int
    , stargate : Bool
    , years : Maybe Int
    , gate : GateTrouble
    , fuel : Int
    , task : Maybe Task
    }


{-| A stargate can damage the ships, or refuse their cargo. It is uncertain when the player does not know the stargates.
-}
type GateTrouble
    = GateFine
    | GateNever
    | GateDanger
    | GateUnload
    | GateUncertain


{-| Where a fleet goes: `owner` and `number` identify it. Planets have no owner here, and a place has none of them.
-}
type alias Target =
    { kind : TargetKind
    , owner : Int
    , number : Int
    , position : Point
    }


type TargetKind
    = ToSpace
    | ToPlanet
    | ToFleet
    | ToMinefield
    | ToPacket
    | ToSalvage
    | ToWormhole
    | ToTrader


{-| Mines are laid during some years, or until another order. A patrol has a range in light-years, or none, and a warp, or
the one that the game chooses. A fleet is transferred to a player.
-}
type Task
    = Transport (List TransportOrder)
    | Colonize
    | RemoteMine
    | Merge
    | Scrap
    | LayMines (Maybe Int)
    | Patrol { range : Maybe Int, warp : Maybe Int }
    | Route
    | Transfer Int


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
    , number : Int
    , radius : Int
    , kind : String
    , technology : String
    , mines : Int
    , decay : Int
    , canDetonate : Bool
    , detonating : Bool
    }


type alias Packet =
    { position : Point
    , owner : Int
    , number : Int
    , warp : Int
    , destination : PlanetId
    , minerals : Minerals
    , capacity : Int
    }


type alias Salvage =
    { position : Point
    , owner : Int
    , number : Int
    , minerals : Minerals
    , capacity : Int
    }


{-| What the fleets of the player threw away this year. They can take it back, but not the fuel.
-}
type alias Jettisoned =
    { position : Point
    , cargo : Cargo
    }


{-| `owner` and `number` only identify it, like for a trader.
-}
type alias Wormhole =
    { position : Point
    , owner : Int
    , number : Int
    , destination : Maybe Point
    }


type alias Trader =
    { position : Point
    , owner : Int
    , number : Int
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
        diplomacy =
            turn.diplomacy

        planets =
            new.planets |> List.map (\one -> ( idOf one, one )) |> Dict.fromList

        idOf one =
            let
                (PlanetId id) =
                    one.id
            in
            id

        fleets =
            new.fleets |> List.map (\one -> ( ( one.owner, one.number ), one )) |> Dict.fromList

        present =
            turn.fleets
                |> List.filter (\one -> one.owner /= turn.player || not (List.member one.number new.gone))
                |> List.map (\one -> ( ( one.owner, one.number ), one ))
                |> Dict.fromList
    in
    { turn
        | research = new.research
        , colonies = new.colonies
        , designs = new.designs
        , starbaseDesigns = new.starbaseDesigns
        , battlePlans = new.battlePlans
        , diplomacy = { diplomacy | relations = new.relations }
        , planets = List.map (\one -> Dict.get (idOf one) planets |> Maybe.withDefault one) turn.planets
        , fleets = Dict.union fleets present |> Dict.values
        , packets = new.packets
        , salvages = new.salvages
        , jettisoned = new.jettisoned
        , minefields = new.minefields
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


{-| Before the name of something that the player has: "Halfling Scout #1".
-}
ownerName : Turn -> Int -> String
ownerName turn id =
    turn.players
        |> List.filter (\one -> one.id == id && one.singular /= "")
        |> List.head
        |> Maybe.map .singular
        |> Maybe.withDefault ("Player " ++ String.fromInt (id + 1) ++ "'s")


playerName : Turn -> Int -> String
playerName turn id =
    turn.players
        |> List.filter (\{ name } -> name /= "")
        |> List.filter (\other -> other.id == id)
        |> List.head
        |> Maybe.map .name
        |> Maybe.withDefault ("Player " ++ String.fromInt (id + 1))


battlePlanName : Turn -> Int -> String
battlePlanName turn id =
    turn.battlePlans |> List.filter (.id >> (==) id) |> List.head |> Maybe.map (.strategy >> .name) |> Maybe.withDefault "Unknown"


designName : Int -> Turn -> String
designName id turn =
    turn.designs |> List.filter (.id >> (==) id) |> List.head |> Maybe.map .name |> Maybe.withDefault "Unknown"


fleetWith : { owner : Int, number : Int } -> Turn -> Maybe Fleet
fleetWith { owner, number } turn =
    turn.fleets |> List.filter (\one -> one.owner == owner && one.number == number) |> List.head


planetWith : PlanetId -> Turn -> Maybe Planet
planetWith id turn =
    turn.planets |> List.filter (\other -> other.id == id) |> List.head


{-| How full a planet is, in percent, as in the original.
-}
capacity : Planet -> Int
capacity { population, maxPopulation } =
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


relation : Turn -> Int -> Relation
relation turn id =
    if id == turn.player then
        Self

    else
        turn.diplomacy.relations
            |> List.filter (\other -> other.player == id)
            |> List.head
            |> Maybe.map .relation
            |> Maybe.withDefault Neutral



-- JSON


{-| Version of the JSON that this module reads: Schema in engine/game/turn.go.
-}
schema : Int
schema =
    33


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
        |> field "diplomacy" (Decode.map3 Diplomacy (Decode.field "relations" (Decode.list relationship)) (Decode.field "fixed" Decode.bool) (Decode.field "longestMessage" Decode.int))
        |> field "designs" (Decode.list design)
        |> field "starbaseDesigns" (Decode.list design)
        |> field "otherDesigns" (Decode.list design)
        |> field "designRules" designRules
        |> field "battlePlans" (Decode.list battlePlan)
        |> field "battlePlanRules" battlePlanRules
        |> field "planets" (Decode.list planet)
        |> field "fleets" (Decode.list fleet)
        |> field "minefields" (Decode.list minefield)
        |> field "packets" (Decode.list packet)
        |> field "salvages" (Decode.list salvage)
        |> field "jettisoned" (Decode.list jettisoned)
        |> field "wormholes" (Decode.list wormhole)
        |> field "traders" (Decode.list trader)
        |> field "scanners" (Decode.list scanner)
        |> field "messages" (Decode.list message)
        |> field "battles" (Decode.list battle)
        |> field "scores" (Decode.list score)
        |> field "victory" victory
        |> field "parameters" parametersOfGame
        |> field "research" research
        |> field "colonies" colonies
        |> field "technologies" (Decode.list technology)


changes : Decoder Changes
changes =
    Decode.succeed Changes
        |> field "planets" (Decode.list planet)
        |> field "fleets" (Decode.list fleet)
        |> field "gone" (Decode.list Decode.int)
        |> field "designs" (Decode.list design)
        |> field "starbaseDesigns" (Decode.list design)
        |> field "battlePlans" (Decode.list battlePlan)
        |> field "relations" (Decode.list relationship)
        |> field "research" research
        |> field "colonies" colonies
        |> field "packets" (Decode.list packet)
        |> field "salvages" (Decode.list salvage)
        |> field "jettisoned" (Decode.list jettisoned)
        |> field "minefields" (Decode.list minefield)


colonies : Decoder Colonies
colonies =
    Decode.map3 Colonies
        (Decode.field "researchGetsLeftovers" Decode.bool)
        (Decode.field "items" (Decode.list queueItem))
        (Decode.field "mostItems" Decode.int)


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
        |> field "hull" (Decode.nullable hull)
        |> field "part" (Decode.nullable (Decode.field "kind" Decode.string))


hull : Decoder Hull
hull =
    let
        slot =
            Decode.map5 Slot
                (Decode.field "x" Decode.int)
                (Decode.field "y" Decode.int)
                (Decode.field "kinds" (Decode.list Decode.string))
                (Decode.field "count" Decode.int)
                (Decode.field "required" Decode.bool)

        area =
            Decode.map4 Area
                (Decode.field "x" Decode.int)
                (Decode.field "y" Decode.int)
                (Decode.field "width" Decode.int)
                (Decode.field "height" Decode.int)
    in
    Decode.map5 Hull
        (Decode.field "starbase" Decode.bool)
        (Decode.field "slots" (Decode.list slot))
        (Decode.field "hold" (Decode.nullable area))
        (Decode.field "dock" (Decode.nullable Decode.int))
        (Decode.field "refuses" (Decode.dict Decode.string))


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
        (Decode.field "singular" Decode.string)
        (Decode.field "dead" Decode.bool)


relationship : Decoder Relationship
relationship =
    Decode.map2 Relationship (Decode.field "player" Decode.int) (Decode.field "relation" (named "relation" relationNames))


encodeRelationship : Relationship -> Encode.Value
encodeRelationship present =
    Encode.object [ ( "player", Encode.int present.player ), ( "relation", encodeNamed relationNames present.relation ) ]


relationNames : List ( String, Relation )
relationNames =
    [ ( "friend", Friend ), ( "neutral", Neutral ), ( "enemy", Enemy ) ]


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
        |> field "starbaseId" (Decode.nullable Decode.int)
        |> field "population" Decode.int
        |> field "maxPopulation" Decode.int
        |> field "defensesSeen" (Decode.nullable Decode.int)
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
        |> field "growth" Decode.int
        |> field "available" Decode.int
        |> field "orbital" Decode.bool
        |> field "operatingMines" Decode.int
        |> field "maxMines" Decode.int
        |> field "maxFactories" Decode.int
        |> field "maxDefenses" Decode.int
        |> field "mostMines" Decode.int
        |> field "mostFactories" Decode.int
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
    Decode.map3 Terraformed
        (Decode.field "value" Decode.int)
        (Decode.field "environment" environment)
        (Decode.field "alone" environment)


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
    Decode.succeed Design
        |> field "id" Decode.int
        |> field "owner" Decode.int
        |> field "name" Decode.string
        |> field "hull" Decode.string
        |> field "picture" Decode.int
        |> field "slots" (Decode.nullable (Decode.list fitting))
        |> field "cost" cost
        |> field "mass" Decode.int
        |> field "fuelCapacity" Decode.int
        |> field "cargoCapacity" Decode.int
        |> field "armor" Decode.int
        |> field "shields" Decode.int
        |> field "rating" Decode.int
        |> field "cloakPercent" Decode.int
        |> field "jamming" Decode.int
        |> field "initiative" Decode.int
        |> field "moves" Decode.int
        |> field "scanner"
            (Decode.nullable
                (Decode.map3 DesignScanner (Decode.field "normal" Decode.int) (Decode.field "penetrating" Decode.int) (Decode.field "cloaks" Decode.int))
            )
        |> field "robots" Decode.int
        |> field "colonizes" Decode.bool
        |> field "maxPopulation" Decode.int
        |> field "existing" Decode.int
        |> field "built" Decode.int
        |> field "received" Decode.bool
        |> field "permanent" Decode.bool


designRules : Decoder DesignRules
designRules =
    Decode.map4 DesignRules
        (Decode.field "ships" Decode.int)
        (Decode.field "starbases" Decode.int)
        (Decode.field "nameLength" Decode.int)
        (Decode.field "pictures" Decode.int)


battlePlan : Decoder BattlePlan
battlePlan =
    Decode.map3 BattlePlan (Decode.field "id" Decode.int) (Decode.field "permanent" Decode.bool) strategy


strategy : Decoder Strategy
strategy =
    let
        foes =
            Decode.oneOf
                [ Decode.map OnePlayer (Decode.field "player" Decode.int)
                , Decode.field "attack" (named "attack" foesNames)
                ]
    in
    Decode.map6 Strategy
        (Decode.field "name" Decode.string)
        (Decode.field "primary" (named "target" preyNames))
        (Decode.field "secondary" (named "target" preyNames))
        (Decode.field "tactic" (named "tactic" tacticNames))
        foes
        (Decode.field "dumpCargo" Decode.bool)


{-| The fields, for the orders that have others.
-}
encodeStrategy : Strategy -> List ( String, Encode.Value )
encodeStrategy plan =
    [ ( "name", Encode.string plan.name )
    , ( "primary", encodeNamed preyNames plan.primary )
    , ( "secondary", encodeNamed preyNames plan.secondary )
    , ( "tactic", encodeNamed tacticNames plan.tactic )
    , ( "dumpCargo", Encode.bool plan.dumpCargo )
    ]
        ++ (case plan.attack of
                OnePlayer id ->
                    [ ( "attack", Encode.string "player" ), ( "player", Encode.int id ) ]

                foes ->
                    [ ( "attack", encodeNamed foesNames foes ), ( "player", Encode.null ) ]
           )


preyNames : List ( String, Prey )
preyNames =
    [ ( "none", NoPrey )
    , ( "any", AnyPrey )
    , ( "starbase", Starbases )
    , ( "armedShips", ArmedShips )
    , ( "bombersFreighters", BombersFreighters )
    , ( "unarmedShips", UnarmedShips )
    , ( "fuelTransports", FuelTransports )
    , ( "freighters", Freighters )
    ]


tacticNames : List ( String, Tactic )
tacticNames =
    [ ( "disengage", Disengage )
    , ( "disengageIfChallenged", DisengageIfChallenged )
    , ( "minimizeDamageToSelf", MinimizeDamageToSelf )
    , ( "maximizeNetDamage", MaximizeNetDamage )
    , ( "maximizeDamageRatio", MaximizeDamageRatio )
    , ( "maximizeDamage", MaximizeDamage )
    ]


foesNames : List ( String, Foes )
foesNames =
    [ ( "nobody", Nobody ), ( "enemies", Enemies ), ( "neutralsAndEnemies", NeutralsAndEnemies ), ( "everyone", Everyone ) ]


battlePlanRules : Decoder BattlePlanRules
battlePlanRules =
    Decode.map3 BattlePlanRules
        (Decode.field "most" Decode.int)
        (Decode.field "nameLength" Decode.int)
        (Decode.field "foes" (Decode.list Decode.int))


fitting : Decoder Fitting
fitting =
    Decode.map2 Fitting (Decode.field "part" Decode.string) (Decode.field "count" Decode.int)


blueprint : Decoder Blueprint
blueprint =
    Decode.map4 Blueprint
        (Decode.field "name" Decode.string)
        (Decode.field "hull" Decode.string)
        (Decode.field "picture" Decode.int)
        (Decode.field "slots" (Decode.list fitting))


{-| The fields, for the orders that have others.
-}
encodeBlueprint : Blueprint -> List ( String, Encode.Value )
encodeBlueprint plan =
    [ ( "name", Encode.string plan.name )
    , ( "hull", Encode.string plan.hull )
    , ( "picture", Encode.int plan.picture )
    , ( "slots", Encode.list (\one -> Encode.object [ ( "part", Encode.string one.part ), ( "count", Encode.int one.count ) ]) plan.slots )
    ]


squadron : Decoder Squadron
squadron =
    Decode.map6 Squadron
        (Decode.field "design" Decode.int)
        (Decode.field "name" Decode.string)
        (Decode.field "class" (Decode.nullable (Decode.andThen classNamed Decode.string)))
        (Decode.field "ships" Decode.int)
        (Decode.field "damaged" Decode.int)
        (Decode.field "damage" Decode.int)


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


encodeMinerals : Minerals -> Encode.Value
encodeMinerals { ironium, boranium, germanium } =
    Encode.object [ ( "ironium", Encode.int ironium ), ( "boranium", Encode.int boranium ), ( "germanium", Encode.int germanium ) ]


encodeCargo : Cargo -> Encode.Value
encodeCargo amounts =
    Encode.object
        [ ( "ironium", Encode.int amounts.minerals.ironium )
        , ( "boranium", Encode.int amounts.minerals.boranium )
        , ( "germanium", Encode.int amounts.minerals.germanium )
        , ( "colonists", Encode.int amounts.colonists )
        , ( "fuel", Encode.int amounts.fuel )
        ]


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
    Decode.succeed Battle
        |> field "id" Decode.int
        |> with point
        |> field "planet" (Decode.nullable (Decode.map PlanetId Decode.int))
        |> field "sides" Decode.int
        |> field "ours" forces
        |> field "theirs" forces
        |> field "classes" (Decode.list (Decode.map2 Tuple.pair (Decode.field "class" (Decode.andThen classNamed Decode.string)) (Decode.field "ships" Decode.int)))
        |> field "tokens" (Decode.list token)
        |> field "phases" (Decode.list battlePhase)


token : Decoder Token
token =
    Decode.succeed Token
        |> field "owner" Decode.int
        |> field "design" Decode.int
        |> field "starbase" Decode.bool
        |> field "name" Decode.string
        |> field "hull" Decode.string
        |> field "class" (Decode.nullable (Decode.andThen classNamed Decode.string))
        |> field "square" square
        |> field "initiative" Decode.int
        |> field "moves" Decode.int
        |> field "jamming" Decode.int
        |> field "primary" (named "target" preyNames)
        |> field "secondary" (named "target" preyNames)
        |> field "tactic" (named "tactic" tacticNames)
        |> field "toLeave" Decode.int
        |> field "state" tokenState


square : Decoder Square
square =
    Decode.map2 Square (Decode.field "x" Decode.int) (Decode.field "y" Decode.int)


tokenState : Decoder TokenState
tokenState =
    Decode.map5 TokenState
        (Decode.field "ships" Decode.int)
        (Decode.field "armor" Decode.int)
        (Decode.field "shields" Decode.int)
        (Decode.field "damaged" Decode.int)
        (Decode.field "damage" Decode.int)


battlePhase : Decoder BattlePhase
battlePhase =
    Decode.map7 BattlePhase
        (Decode.field "round" Decode.int)
        (Decode.field "token" Decode.int)
        (Decode.field "square" (Decode.nullable square))
        (Decode.field "tactic" (named "tactic" tacticNames))
        (Decode.field "toLeave" Decode.int)
        (Decode.field "attack" (Decode.nullable attack))
        (Decode.field "changes" (Decode.list (Decode.map2 Tuple.pair (Decode.field "token" Decode.int) tokenState)))


attack : Decoder Attack
attack =
    Decode.map6 Attack
        (Decode.field "target" Decode.int)
        (Decode.field "shields" Decode.int)
        (Decode.field "armor" Decode.int)
        (Decode.field "killed" Decode.int)
        (Decode.field "deflected" (named "deflection" [ ( "", NoneDeflected ), ( "some", SomeDeflected ), ( "all", AllDeflected ) ]))
        (Decode.field "shots" (Decode.list shot))


shot : Decoder Shot
shot =
    Decode.map4 Shot
        (Decode.field "token" Decode.int)
        (Decode.field "weapon" (named "weapon" [ ( "beam", Beam ), ( "strongBeam", StrongBeam ), ( "torpedo", Torpedo ) ]))
        (Decode.field "hit" Decode.bool)
        (Decode.field "kills" Decode.bool)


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

                    "designs" ->
                        Decode.succeed GotoDesigns

                    "relations" ->
                        Decode.succeed GotoRelations

                    "technology" ->
                        Decode.map GotoTechnology (Decode.field "name" Decode.string)

                    _ ->
                        Decode.fail ("Unknown goto: " ++ kind)
            )


waypoint : Decoder Waypoint
waypoint =
    Decode.succeed Waypoint
        |> with point
        |> field "name" Decode.string
        |> field "to" target
        |> field "warp" Decode.int
        |> field "stargate" Decode.bool
        |> field "years" (Decode.nullable Decode.int)
        |> field "gate"
            (named "gate"
                [ ( "", GateFine ), ( "never", GateNever ), ( "danger", GateDanger ), ( "unload", GateUnload ), ( "uncertain", GateUncertain ) ]
            )
        |> field "fuel" Decode.int
        |> field "task" (Decode.nullable task)


target : Decoder Target
target =
    Decode.map4 Target
        (Decode.field "kind" (named "target" targetKinds))
        (Decode.field "owner" Decode.int)
        (Decode.field "number" Decode.int)
        point


targetKinds : List ( String, TargetKind )
targetKinds =
    [ ( "space", ToSpace )
    , ( "planet", ToPlanet )
    , ( "fleet", ToFleet )
    , ( "minefield", ToMinefield )
    , ( "packet", ToPacket )
    , ( "salvage", ToSalvage )
    , ( "wormhole", ToWormhole )
    , ( "trader", ToTrader )
    ]


encodeTarget : Target -> Encode.Value
encodeTarget { kind, owner, number, position } =
    Encode.object
        [ ( "kind", encodeNamed targetKinds kind )
        , ( "owner", Encode.int owner )
        , ( "number", Encode.int number )
        , ( "x", Encode.int position.x )
        , ( "y", Encode.int position.y )
        ]


orders : Decoder Orders
orders =
    Decode.succeed Orders
        |> field "mass" Decode.int
        |> field "cloak" Decode.int
        |> field "battlePlan" Decode.int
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
                        Decode.map2 (\distance warp -> Patrol { range = distance, warp = warp })
                            (Decode.field "range" (Decode.nullable Decode.int))
                            (Decode.field "warp" (Decode.nullable Decode.int))

                    "route" ->
                        Decode.succeed Route

                    "transfer" ->
                        Decode.map Transfer (Decode.field "player" Decode.int)

                    _ ->
                        Decode.fail ("Unknown task: " ++ kind)
            )


{-| With all the fields that the engine gives.
-}
encodeTask : Task -> Encode.Value
encodeTask order =
    let
        encoded kind { transports, years, distance, warp, to } =
            Encode.object
                [ ( "kind", Encode.string kind )
                , ( "transports", Encode.list encodeTransport transports )
                , ( "years", nullable years )
                , ( "range", nullable distance )
                , ( "warp", nullable warp )
                , ( "player", nullable to )
                ]

        nullable =
            Maybe.map Encode.int >> Maybe.withDefault Encode.null

        plain =
            { transports = [], years = Nothing, distance = Nothing, warp = Nothing, to = Nothing }
    in
    case order of
        Transport list ->
            encoded "transport" { plain | transports = list }

        Colonize ->
            encoded "colonize" plain

        RemoteMine ->
            encoded "remoteMine" plain

        Merge ->
            encoded "merge" plain

        Scrap ->
            encoded "scrap" plain

        LayMines years ->
            encoded "layMines" { plain | years = years }

        Patrol patrol ->
            encoded "patrol" { plain | distance = patrol.range, warp = patrol.warp }

        Route ->
            encoded "route" plain

        Transfer to ->
            encoded "transfer" { plain | to = Just to }


transportOrder : Decoder TransportOrder
transportOrder =
    Decode.map3 TransportOrder
        (Decode.field "cargo" (named "cargo" cargoKinds))
        (Decode.field "action" (named "action" transportActions))
        (Decode.field "amount" Decode.int)


encodeTransport : TransportOrder -> Encode.Value
encodeTransport order =
    Encode.object
        [ ( "cargo", encodeNamed cargoKinds order.cargo )
        , ( "action", encodeNamed transportActions order.action )
        , ( "amount", Encode.int order.amount )
        ]


cargoKinds : List ( String, CargoKind )
cargoKinds =
    [ ( "ironium", Ironium ), ( "boranium", Boranium ), ( "germanium", Germanium ), ( "colonists", Colonists ), ( "fuel", Fuel ) ]


transportActions : List ( String, TransportAction )
transportActions =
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


{-| The tests check that no value is missing in the lists: it would be null.
-}
encodeNamed : List ( String, a ) -> a -> Encode.Value
encodeNamed values value =
    values |> List.filter (Tuple.second >> (==) value) |> List.head |> Maybe.map (Tuple.first >> Encode.string) |> Maybe.withDefault Encode.null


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


parametersOfGame : Decoder Parameters
parametersOfGame =
    Decode.succeed Parameters
        |> field "universeSize" Decode.string
        |> field "density" Decode.string
        |> field "playerPositions" Decode.string
        |> field "maximumMinerals" Decode.bool
        |> field "slowerTech" Decode.bool
        |> field "acceleratedPlay" Decode.bool
        |> field "noRandomEvents" Decode.bool
        |> field "computersAllied" Decode.bool
        |> field "publicScores" Decode.bool
        |> field "galaxyClumping" Decode.bool


minefield : Decoder Minefield
minefield =
    Decode.map8 Minefield
        point
        (Decode.field "owner" Decode.int)
        (Decode.field "number" Decode.int)
        (Decode.field "radius" Decode.int)
        (Decode.field "type" Decode.string)
        (Decode.field "technology" Decode.string)
        (Decode.field "mines" Decode.int)
        (Decode.field "decay" Decode.int)
        |> field "canDetonate" Decode.bool
        |> field "detonating" Decode.bool


packet : Decoder Packet
packet =
    Decode.map7 Packet
        point
        (Decode.field "owner" Decode.int)
        (Decode.field "number" Decode.int)
        (Decode.field "warp" Decode.int)
        (Decode.field "destination" (Decode.map PlanetId Decode.int))
        (Decode.field "minerals" minerals)
        (Decode.field "capacity" Decode.int)


salvage : Decoder Salvage
salvage =
    Decode.map5 Salvage
        point
        (Decode.field "owner" Decode.int)
        (Decode.field "number" Decode.int)
        (Decode.field "minerals" minerals)
        (Decode.field "capacity" Decode.int)


jettisoned : Decoder Jettisoned
jettisoned =
    Decode.map2 Jettisoned point (Decode.field "cargo" cargo)


wormhole : Decoder Wormhole
wormhole =
    Decode.map4 Wormhole
        point
        (Decode.field "owner" Decode.int)
        (Decode.field "number" Decode.int)
        (Decode.field "destination" (Decode.nullable point))


trader : Decoder Trader
trader =
    Decode.map5 Trader
        point
        (Decode.field "owner" Decode.int)
        (Decode.field "number" Decode.int)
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
