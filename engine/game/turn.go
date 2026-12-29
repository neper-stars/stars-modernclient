// Package game describes the game as a player sees it, and the orders they give.
//
// It knows nothing of the files of the original game, nor of its limits: files
// are the business of package legacy, that will disappear with them. The JSON of
// these types is what the interface, and later neper and MCP, exchange.
package game

// Schema is the version of the JSON. Change it with the decoders in Elm.
const Schema = 37

// Turn is what a player knows this year. It only holds what the game shows to a
// human. Distances are in light-years, and Y grows towards the top of the map.
type Turn struct {
	Schema int `json:"schema"`
	// ID is the same for all the years and players of a game, and different for
	// another game, even with the same name.
	ID     string `json:"id"`
	Game   string `json:"game"`
	Year   int    `json:"year"`
	Player int    `json:"player"` // an ID of Players

	// Race is what the race of the player tolerates.
	Race Race `json:"race"`

	Players   []Player  `json:"players"`
	Diplomacy Diplomacy `json:"diplomacy"`
	// Designs are the ships that the player can build or has, and StarbaseDesigns their starbases, both by ID.
	// OtherDesigns are the ships and the starbases of the others that the player saw.
	Designs         []Design    `json:"designs"`
	StarbaseDesigns []Design    `json:"starbaseDesigns"`
	OtherDesigns    []Design    `json:"otherDesigns"`
	DesignRules     DesignRules `json:"designRules"`
	// BattlePlans are those of the player, in the order of the game.
	BattlePlans     []BattlePlan    `json:"battlePlans"`
	BattlePlanRules BattlePlanRules `json:"battlePlanRules"`
	Planets         []Planet        `json:"planets"`
	Fleets          []Fleet         `json:"fleets"`
	Minefields      []Minefield     `json:"minefields"`
	Packets         []Packet        `json:"packets"`
	Salvages        []Salvage       `json:"salvages"`
	// Jettisoned is only what the orders of this year throw away.
	Jettisoned []Jettisoned `json:"jettisoned"`
	Wormholes  []Wormhole   `json:"wormholes"`
	Traders    []Trader     `json:"traders"`
	Scanners   []Scanner    `json:"scanners"`
	// Messages are in the order that the player reads them.
	Messages []Message `json:"messages"`
	Battles  []Battle  `json:"battles"`
	// Scores are by player, then by year. Those of the other players are only known when they are public.
	Scores  []Score `json:"scores"`
	Victory Victory `json:"victory"`
	// Parameters are those of the new game.
	Rules Rules `json:"rules"`

	Research ResearchStatus `json:"research"`
	Colonies ColoniesPlan   `json:"colonies"`
	// Technologies are those that the race can use one day, and those of the other races, in the order in which the
	// game shows them. Their names are unique.
	Technologies []Technology `json:"technologies"`
}

// ColoniesPlan is what new colonies will get.
type ColoniesPlan struct {
	Colonies
	// MostItems is how many lines it can have.
	MostItems int `json:"mostItems"`
}

// ResearchStatus is what the player learns.
type ResearchStatus struct {
	Fields []Field `json:"fields"`
	// Current is the field that the player researches now.
	Current TechField `json:"current"`
	// Next is the field that comes after it. It can also be SameField or LowestField.
	Next TechField `json:"next"`
	// Percent of the resources goes to research, before what the queues leave.
	Percent int `json:"percent"`
	// Resources are those of all the planets in a year. Budget is what research should get next year.
	Resources int `json:"resources"`
	Budget    int `json:"budget"`
	LastYear  int `json:"lastYear"`
	// Generalized is true when all the fields get a part of the budget.
	Generalized bool `json:"generalized"`
	// BleedingEdge is true when new technologies cost more.
	BleedingEdge bool `json:"bleedingEdge"`
}

// Field of research.
type Field struct {
	Name  TechField `json:"name"`
	Level int       `json:"level"`
	// Needed is what the next level still costs, nil at the last one.
	Needed *int `json:"needed"`
	// Years is how long it takes if it is the current field, nil for ever, or at the last level.
	Years *int `json:"years"`
}

// Technology is a part, a hull, or something for planets.
type Technology struct {
	Name string `json:"name"`
	// Levels are those that it needs, by field. Those that are not there do not matter.
	Levels map[TechField]int `json:"levels"`
	// Category is its name in the game: "Engines".
	Category string `json:"category"`
	// Useful is true when the race can use it, and has no better way to have the same.
	Useful bool `json:"useful"`
	// Research is what the missing levels will cost. It is 0 when the player can use the technology now, and nil when
	// the race never will.
	Research *int `json:"research"`
	// BleedingEdge is true when it costs more because it is new.
	BleedingEdge bool `json:"bleedingEdge"`
	// Cost is what the player pays for one now.
	Cost Cost `json:"cost"`
	// Mass is in kT.
	Mass int `json:"mass"`

	// Stats, Texts, Warning and Requirement are what the game writes about it.
	Stats []Stat   `json:"stats"`
	Texts []string `json:"texts"`
	// Warning is empty for most.
	Warning string `json:"warning"`
	// Requirement is what a race must have to use it, or not. It is empty when all can.
	Requirement string `json:"requirement"`

	// Fuel is for an engine: the percentage that it uses at each warp, from 0. SafeWarp is the fastest without danger.
	Fuel     []int `json:"fuel"`
	SafeWarp int   `json:"safeWarp"`
	// Coverage is for the defenses of a planet.
	Coverage []Coverage `json:"coverage"`

	// Hull and Part are for the technologies that make a design. Both are nil for the others.
	Hull *Hull `json:"hull"`
	Part *Part `json:"part"`
}

// Cost is what the player pays.
type Cost struct {
	Minerals
	Resources int `json:"resources"`
}

// Stat is a line like "Armor Strength: 50".
type Stat struct {
	Name  string `json:"name"`
	Value string `json:"value"`
}

// Coverage is the part of the bombs that some defenses stop, from 0 to 1.
type Coverage struct {
	Defenses int     `json:"defenses"`
	Standard float64 `json:"standard"`
	// Smart is for the smart bombs.
	Smart float64 `json:"smart"`
}

// Score is the one of a player in a year.
type Score struct {
	Player int `json:"player"`
	Year   int `json:"year"`
	// Rank is 1 for the best, and nil for the earlier years.
	Rank         *int `json:"rank"`
	Score        int  `json:"score"`
	Resources    int  `json:"resources"`
	Planets      int  `json:"planets"`
	Starbases    int  `json:"starbases"`
	UnarmedShips int  `json:"unarmedShips"`
	EscortShips  int  `json:"escortShips"`
	CapitalShips int  `json:"capitalShips"`
	TechLevels   int  `json:"techLevels"`
	// Met are the victory conditions that the player meets, also those that do not count in this game.
	Met []ConditionKind `json:"met"`
	// Winner is true when the player meets all that is needed to win.
	Winner bool `json:"winner"`
}

// Rules are what was chosen when the game was created. The JSON is the one of the rules in astrum: Api.Rules, that shows them
// here too, decodes it. The sizes, densities and distances are the numbers of the game.
type Rules struct {
	UniverseSize                    int  `json:"universeSize"`
	Density                         int  `json:"density"`
	StartingDistance                int  `json:"startingDistance"`
	MaximumMinerals                 bool `json:"maximumMinerals"`
	SlowerTechAdvances              bool `json:"slowerTechAdvances"`
	AcceleratedBBSPlay              bool `json:"acceleratedBbsPlay"`
	NoRandomEvents                  bool `json:"noRandomEvents"`
	ComputerPlayersFormAlliances    bool `json:"computerPlayersFormAlliances"`
	PublicPlayerScores              bool `json:"publicPlayerScores"`
	GalaxyClumping                  bool `json:"galaxyClumping"`
	OwnsPercentOfPlanets            bool `json:"vcOwnsPercentOfPlanets"`
	OwnsPercentOfPlanetsValue       int  `json:"vcOwnsPercentOfPlanetsValue"`
	AttainTechInFields              bool `json:"vcAttainTechInFields"`
	AttainTechInFieldsTechValue     int  `json:"vcAttainTechInFieldsTechValue"`
	AttainTechInFieldsFieldsValue   int  `json:"vcAttainTechInFieldsFieldsValue"`
	ExceedScoreOf                   bool `json:"vcExceedScoreOf"`
	ExceedScoreOfValue              int  `json:"vcExceedScoreOfValue"`
	ExceedNextPlayerScoreBy         bool `json:"vcExceedNextPlayerScoreBy"`
	ExceedNextPlayerScoreByValue    int  `json:"vcExceedNextPlayerScoreByValue"`
	HasProductionCapacityOf         bool `json:"vcHasProductionCapacityOf"`
	HasProductionCapacityOfValue    int  `json:"vcHasProductionCapacityOfValue"`
	OwnsCapitalShips                bool `json:"vcOwnsCapitalShips"`
	OwnsCapitalShipsValue           int  `json:"vcOwnsCapitalShipsValue"`
	HaveHighestScoreAfterYears      bool `json:"vcHaveHighestScoreAfterYears"`
	HaveHighestScoreAfterYearsValue int  `json:"vcHaveHighestScoreAfterYearsValue"`
	WinnerMustMeet                  int  `json:"vcWinnerMustMeet"`
	MinYearsBeforeWinner            int  `json:"vcMinYearsBeforeWinner"`
}

// Victory is how to win the game.
type Victory struct {
	// Conditions are all of them, in the order in which the game shows them.
	Conditions []Condition `json:"conditions"`
	// Needed is how many of the chosen ones the winner must meet, and Years how long the game lasts at least.
	Needed int `json:"needed"`
	Years  int `json:"years"`
}

// Condition is a way to win.
type Condition struct {
	Kind ConditionKind `json:"kind"`
	// Chosen is false when it does not count in this game.
	Chosen bool `json:"chosen"`
	Value  int  `json:"value"`
	// Fields is how many of them must be at the level of AttainTech, 0 for the others.
	Fields int `json:"fields"`
}

// ConditionKind is what a condition is about.
type ConditionKind string

// What the Value of each condition is.
const (
	OwnPlanets      ConditionKind = "planets"      // planets
	AttainTech      ConditionKind = "tech"         // level
	ExceedScore     ConditionKind = "score"        // points
	ExceedSecond    ConditionKind = "second"       // percent more than the second player
	HaveProduction  ConditionKind = "production"   // thousands of resources
	OwnCapitalShips ConditionKind = "capitalShips" // ships
	HighestScore    ConditionKind = "highest"      // years
)

// Message is what the game, or another player, tells the player.
type Message struct {
	Text string `json:"text"`
	// From is nil when the game sent it. To is nil when it was sent to everybody, and in the messages of the game.
	From *int `json:"from"`
	To   *int `json:"to"`
	// Goto is nil when the message is about nothing in particular.
	Goto *Goto `json:"goto"`
	// Topic is the same for the messages that are filtered together, and 0 for those of the players.
	Topic int `json:"topic"`
	// Filtered is true when the player does not want to see the messages of this topic.
	Filtered bool `json:"filtered"`
}

// GotoKind is what a message is about.
type GotoKind string

// What messages are about: a planet and its production have a Number, a fleet an Owner and a Number, a place a Point, a battle a Number and a Point.
const (
	GotoPlanet GotoKind = "planet"
	// GotoProduction is a planet of the player, then its production.
	GotoProduction GotoKind = "production"
	GotoFleet      GotoKind = "fleet"
	GotoPlace      GotoKind = "place"
	// GotoBattle is a battle, with its ID and its place. The player may have no recording of it.
	GotoBattle GotoKind = "battle"
	// GotoBattles is the report of battles.
	GotoBattles GotoKind = "battles"
	// GotoScores is the report of scores.
	GotoScores GotoKind = "scores"
	// GotoResearch is the page of research.
	GotoResearch GotoKind = "research"
	// GotoDesigns is the page of the designs.
	GotoDesigns GotoKind = "designs"
	// GotoRelations is where the player changes their relations.
	GotoRelations GotoKind = "relations"
	// GotoTechnology is a technology, with its Name.
	GotoTechnology GotoKind = "technology"
)

// Goto is what a message is about.
type Goto struct {
	Point
	Kind   GotoKind `json:"kind"`
	Owner  int      `json:"owner"`
	Number int      `json:"number"`
	Name   string   `json:"name"`
}

// Player is somebody the player met, or the player.
type Player struct {
	ID   int    `json:"id"` // from 0, displayed as ID+1
	Name string `json:"name"`
	// Singular names what the player has: "Halfling Scout #1". Both are empty when the race is unknown.
	Singular string `json:"singular"`
	// Dead is true when the player lost everything.
	Dead bool `json:"dead"`
}

// Diplomacy is what the player decided about the others.
type Diplomacy struct {
	// Relations are with all the other players of the game, by ID, even those that the player never met.
	Relations []Relationship `json:"relations"`
	// Fixed is true when the player cannot change them: in a game without other humans.
	Fixed bool `json:"fixed"`
	// LongestMessage is how many characters the player can write in a message, and 0 when they cannot send any. The end
	// of a line counts for two.
	LongestMessage int `json:"longestMessage"`
}

// Relationship is the relation with a player.
type Relationship struct {
	Player   int      `json:"player"`
	Relation Relation `json:"relation"`
}

// Relation is how the player treats somebody.
type Relation string

// The relations.
const (
	Friend  Relation = "friend"
	Neutral Relation = "neutral"
	Enemy   Relation = "enemy"
)

// ShipClass is what a ship is for, according to its hull.
type ShipClass string

// The classes, in the order of the game.
const (
	Colony        ShipClass = "colony"
	Freighter     ShipClass = "freighter"
	Scout         ShipClass = "scout"
	Warship       ShipClass = "warship"
	Utility       ShipClass = "utility"
	Bomber        ShipClass = "bomber"
	Miner         ShipClass = "miner"
	FuelTransport ShipClass = "fuelTransport"
)

// Race is the race of the player.
type Race struct {
	Name       string `json:"name"`
	PluralName string `json:"pluralName"`

	// Where it can live. A factor is nil when the race is immune to it.
	Gravity     *Range `json:"gravity"`
	Temperature *Range `json:"temperature"`
	Radiation   *Range `json:"radiation"`
	// TerraformsAtOnce is true for the race that needs no time to terraform: only
	// the terraformed value of planets matters to it.
	TerraformsAtOnce bool `json:"terraformsAtOnce"`
	// HabitableOdds is N when it can live on one planet of N, and 0 when it can live on all.
	HabitableOdds int `json:"habitableOdds"`
	// Growth is what the player chose for a year, in percents. Traits can change it.
	Growth int `json:"growth"`
	// TrueGrowth has the effect of the traits.
	TrueGrowth int `json:"trueGrowth"`
	// Thrifty is true when its engines burn less, CargoJumps when its cargo can go through stargates, and
	// CargoHides when its cargo does not make a fleet easier to see.
	Thrifty    bool `json:"thrifty"`
	CargoJumps bool `json:"cargoJumps"`
	CargoHides bool `json:"cargoHides"`

	// AdvantagePoints are those that the player did not use, and LeftoverPoints is what they bought: "Mines".
	AdvantagePoints int     `json:"advantagePoints"`
	LeftoverPoints  string  `json:"leftoverPoints"`
	PrimaryTrait    Trait   `json:"primaryTrait"`
	LesserTraits    []Trait `json:"lesserTraits"`

	// ColonistsPerResource is 0 for the race whose resources come from its energy level instead: the more, the lower
	// EnergyDivisor is.
	ColonistsPerResource int `json:"colonistsPerResource"`
	EnergyDivisor        int `json:"energyDivisor"`
	// Factories and Mines are nil for the race that has none.
	Factories *Installation `json:"factories"`
	Mines     *Installation `json:"mines"`
	// CheapFactories is true when they need less germanium.
	CheapFactories bool `json:"cheapFactories"`

	ResearchCosts map[TechField]ResearchCost `json:"researchCosts"`
	// ExpensiveFieldsStartAt is the level at the start of the game of the fields that cost extra, 0 when they have none.
	ExpensiveFieldsStartAt int `json:"expensiveFieldsStartAt"`
}

// Trait is what makes a race special, with what the game writes about it.
type Trait struct {
	Name string `json:"name"`
	Text string `json:"text"`
}

// Installation is what 10 factories or mines make in a year, what one costs in resources, and how many of them 10,000
// colonists operate.
type Installation struct {
	Output   int `json:"output"`
	Cost     int `json:"cost"`
	Operated int `json:"operated"`
}

// ResearchCost is what a race pays for a field, compared with the others.
type ResearchCost string

// What the research of a field can cost.
const (
	CostsExtra    ResearchCost = "extra"
	CostsStandard ResearchCost = "standard"
	CostsLess     ResearchCost = "less"
)

// Range is in the unit of Environment.
type Range struct {
	Low  int `json:"low"`
	High int `json:"high"`
}

// Environment is the conditions on a planet, each from 0 to 100. The interface
// displays them in g, degrees and mR.
type Environment struct {
	Gravity     int `json:"gravity"`
	Temperature int `json:"temperature"`
	Radiation   int `json:"radiation"`
}

// Point is a place on the map.
type Point struct {
	X int `json:"x"`
	Y int `json:"y"`
}

// Course is where something seems to go: a vector of length 1.
type Course struct {
	X float64 `json:"x"`
	Y float64 `json:"y"`
}

// Minerals are in kT on a planet or in a ship. As concentrations, they have no unit.
type Minerals struct {
	Ironium   int `json:"ironium"`
	Boranium  int `json:"boranium"`
	Germanium int `json:"germanium"`
}

// Planet is a planet of the map.
type Planet struct {
	Point
	ID    int    `json:"id"` // from 0, displayed as ID+1
	Name  string `json:"name"`
	Owner *int   `json:"owner"` // nil without colonists, or when they were never seen
	// Reported is the year of what the player knows of the planet. Nil when they never saw it.
	Reported *int `json:"reported"`

	Homeworld bool `json:"homeworld"`
	Starbase  bool `json:"starbase"`
	// StarbaseDesign is the name of the design, empty when the player does not know it.
	StarbaseDesign string `json:"starbaseDesign"`
	// StarbaseID is the ID of the design among the starbases of its owner. Nil when the player does not know it.
	StarbaseID *int `json:"starbaseId"`
	// Population is exact for the planets of the player, and approximate for others.
	Population int `json:"population"`
	// MaxPopulation is how many colonists of the player the planet can support, 0 when it was never scanned.
	MaxPopulation int `json:"maxPopulation"`
	// DefensesSeen is about how many bombs the defenses of another player stop, in percent. Nil when nobody has any
	// reason to look.
	DefensesSeen *int `json:"defensesSeen"`
	// Value is what the planet is worth for the race of the player, in percent. Nil
	// for the planets that were never scanned, like Environment and Concentration.
	Value *int `json:"value"`
	// Terraformed is the planet after all the terraforming that the player can do
	// with their present technology.
	Terraformed *Terraformed `json:"terraformed"`
	Environment *Environment `json:"environment"`
	// Original is the environment before anyone terraformed the planet.
	Original      *Environment `json:"original"`
	Concentration *Minerals    `json:"concentration"`
	// Surface is nil when the player does not know it.
	Surface *Minerals `json:"surface"`
	// Mined is what the mines or the fleets of the player will add to it until next year. Nil without them.
	Mined *Minerals `json:"mined"`
	// Installations is nil for the planets of others.
	Installations *Installations `json:"installations"`
	// Economy is nil for the planets of others.
	Economy *Economy `json:"economy"`
}

// Terraformed is what a planet can become.
type Terraformed struct {
	Value       int         `json:"value"`
	Environment Environment `json:"environment"`
	// Alone is the value of the planet when only one of the factors becomes as in Environment.
	Alone Environment `json:"alone"`
}

// Installations are what the player built on a planet.
type Installations struct {
	Mines     int `json:"mines"`
	Factories int `json:"factories"`
	Defenses  int `json:"defenses"`
}

// Economy is what a planet of the player produces, and what it could.
type Economy struct {
	Resources int `json:"resources"` // this year
	// Growth is how many more colonists there will be next year if none comes or leaves. Negative when they die.
	Growth int `json:"growth"`
	// Orbital is true for a race that lives in its starbases: its people mine by themselves as OperatingMines, and it
	// has neither factories nor defenses.
	Orbital        bool `json:"orbital"`
	OperatingMines int  `json:"operatingMines"`
	// MaxMines, MaxFactories and MaxDefenses are what the present population can operate.
	MaxMines     int `json:"maxMines"`
	MaxFactories int `json:"maxFactories"`
	MaxDefenses  int `json:"maxDefenses"`
	// MostMines and MostFactories are for a full planet.
	MostMines     int `json:"mostMines"`
	MostFactories int `json:"mostFactories"`
	// Coverage is the share of the bombs that the defenses stop, from 0 to 1.
	Coverage float64 `json:"coverage"`
	// DefenseType is the name of the defenses, empty without any.
	DefenseType string `json:"defenseType"`
	// Scanner is nil without any.
	Scanner *PlanetScanner `json:"scanner"`
	// Starbase is nil without any.
	Starbase *Starbase `json:"starbase"`
	// Products are what the player can add to the queue.
	Products []Buildable `json:"products"`
	// OrbitingMines are those of each fleet that mines this planet, for an orbital race.
	OrbitingMines []int     `json:"orbitingMines"`
	Fractions     Fractions `json:"fractions"`
	Plan
}

// Fractions are what the game does not show, because it rounds. Without them, forecasts are sometimes wrong by a year.
type Fractions struct {
	Population int `json:"population"` // of 100 colonists, in percent
	// Concentration is what remains of the last percent, in 1/256. 0 is for all of it.
	Concentration Minerals `json:"concentration"`
}

// Plan is what the player decides for a planet, and what comes of it.
type Plan struct {
	// Available are the resources of this year that research leaves.
	Available int `json:"available"`
	// Packets is where the mass driver throws. Nil when it is not set.
	Packets *PacketTarget `json:"packets"`
	// Route is the ID of the planet where new fleets go.
	Route *int `json:"route"`
	// ResearchGetsLeftovers is true when production is served before research.
	ResearchGetsLeftovers bool         `json:"researchGetsLeftovers"`
	Queue                 []Production `json:"queue"`
}

// Changes are what the orders of the player change in their turn.
type Changes struct {
	// Planets and Fleets are those that are not as they were. Some fleets can be new, and some are of others: those
	// that the player robs, or whose cargo they see.
	Planets []Planet `json:"planets"`
	Fleets  []Fleet  `json:"fleets"`
	// Gone are the numbers of the fleets of the player that do not exist any more.
	Gone []int `json:"gone"`
	// Designs and StarbaseDesigns are all those of the player.
	Designs         []Design       `json:"designs"`
	StarbaseDesigns []Design       `json:"starbaseDesigns"`
	BattlePlans     []BattlePlan   `json:"battlePlans"` // all of them
	Relations       []Relationship `json:"relations"`   // all of them
	Research        ResearchStatus `json:"research"`
	Colonies        ColoniesPlan   `json:"colonies"`
	// Packets, Salvages and Jettisoned are all of them.
	Packets    []Packet     `json:"packets"`
	Salvages   []Salvage    `json:"salvages"`
	Jettisoned []Jettisoned `json:"jettisoned"`
	Minefields []Minefield  `json:"minefields"` // all of them
}

// Buildable is something that a planet can add to its queue.
type Buildable struct {
	Product
	Auto bool   `json:"auto"`
	Name string `json:"name"`
	Cost Cost   `json:"cost"` // of one
	// InLine is the most that one line of the queue can have.
	InLine int `json:"inLine"`
	// Limit is the most that the whole queue can have, nil without any.
	Limit *int `json:"limit"`
}

// PlanetScanner is the scanner of a planet of the player. The ranges are in light-years.
type PlanetScanner struct {
	Name        string `json:"name"`
	Normal      int    `json:"normal"`
	Penetrating int    `json:"penetrating"`
}

// Starbase is one of the player.
type Starbase struct {
	// Design is the ID of its design.
	Design int `json:"design"`
	// Dock is the mass of the ships that it can build, in kT: 0 for none, nil for any.
	Dock    *int `json:"dock"`
	Armor   int  `json:"armor"`
	Shields int  `json:"shields"`
	// Damage of the armor, in percent.
	Damage int `json:"damage"`
	// Driver is the warp of the mass driver, 0 without any, and Drivers is true with two of them.
	Driver  int  `json:"driver"`
	Drivers bool `json:"drivers"`
	// Gate is nil without a stargate.
	Gate *Stargate `json:"gate"`
}

// Stargate has the limits that ships can exceed, with damage. Nil is for no limit.
type Stargate struct {
	Mass  *int `json:"mass"`  // kT, of one ship
	Range *int `json:"range"` // light-years
}

// PacketTarget is the destination of the packets that a planet throws.
type PacketTarget struct {
	Planet int `json:"planet"` // an ID
	Warp   int `json:"warp"`
}

// Production is one line of the production queue.
type Production struct {
	QueueItem
	Name string `json:"name"`
	Cost Cost   `json:"cost"` // of one
	// Percent is how much of the first one is already paid.
	Percent int `json:"percent"`
	// First and Last are the years, from 1 for the next one, when the first and the last will be built, by
	// rules.Forecast.
	First int `json:"first"`
	Last  int `json:"last"`
}

// Fleet is a fleet of the player, or one the player sees.
type Fleet struct {
	Point
	Owner  int    `json:"owner"`
	Number int    `json:"number"` // from 0 for each owner, displayed as Number+1
	Name   string `json:"name"`
	// Named is true when the player chose the name of their fleet. Otherwise it comes from its ships.
	Named bool `json:"named"`
	Ships int  `json:"ships"`
	// Composition has one entry for each design of the fleet.
	Composition []Squadron `json:"composition"`
	// Primary is the design that stands for the fleet: the one with the most ships. -1 without ships.
	Primary int `json:"primary"`
	// Busy is true for a fleet of the player that works where it is: it mines, lays
	// mines, patrols, or is being scrapped.
	Busy bool `json:"busy"`
	// Cargo is nil when the player does not know it. Of the fleets of others, a thief only knows the minerals.
	Cargo *Cargo `json:"cargo"`
	// Route is where a fleet of the player goes, without its present position.
	Route []Waypoint `json:"route"`
	// Orders is nil for the fleets of others.
	Orders *Orders `json:"orders"`
	// Seen is nil for the fleets of the player.
	Seen *SeenFleet `json:"seen"`
}

// Squadron is the ships of the same design in a fleet.
type Squadron struct {
	Design int    `json:"design"` // an ID of Designs, for the fleets of the player
	Name   string `json:"name"`   // of the design, empty when the player does not know it
	// Class is nil when the player does not know the design.
	Class *ShipClass `json:"class"`
	Ships int        `json:"ships"`
	// Damaged is the percentage of the ships that are damaged, and Damage what each of them lost, in 1/500 of its armor.
	Damaged int `json:"damaged"`
	Damage  int `json:"damage"`
}

// Cargo is what a fleet carries: minerals in kT, and its fuel in mg.
type Cargo struct {
	Minerals
	Colonists int `json:"colonists"` // people: 100 of them weigh 1 kT
	Fuel      int `json:"fuel"`
}

// Orders is what else the player knows of an own fleet.
type Orders struct {
	Mass       int `json:"mass"`       // kT, with the cargo
	Cloak      int `json:"cloak"`      // percent
	BattlePlan int `json:"battlePlan"` // an ID of BattlePlans
	// Repeat is true when the fleet starts its route again at the end.
	Repeat bool `json:"repeat"`
	// Here is the task where the fleet is now.
	Here *Task `json:"here"`
	// Mines is how many mines the fleet lays in a year, and Sweeps how many it can remove.
	Mines  int `json:"mines"`
	Sweeps int `json:"sweeps"`
	// FuelCapacity is in mg, and CargoCapacity in kT.
	FuelCapacity  int `json:"fuelCapacity"`
	CargoCapacity int `json:"cargoCapacity"`
	// Range is how far the fleet can go with its fuel, in light-years, nil when it does not burn any.
	Range *int `json:"range"`
}

// Waypoint is a destination of a fleet of the player.
type Waypoint struct {
	Point
	// Name of the planet, fleet or object there, empty in deep space.
	Name string `json:"name"`
	Leg
	// Years is how long the flight from the previous waypoint lasts. It is nil when the fleet never arrives, or when
	// Gate is not empty.
	Years *int `json:"years"`
	// Gate is why the fleet could not go through a stargate, empty when it can.
	Gate GateTrouble `json:"gate"`
	// Fuel is the most that the fleet needs to get here from where it is now.
	Fuel int `json:"fuel"`
}

// GateTrouble is why a jump between two stargates may go wrong.
type GateTrouble string

// The troubles.
const (
	GateFine      GateTrouble = ""
	GateNever     GateTrouble = "never"     // no stargate, or too far, or too heavy
	GateDanger    GateTrouble = "danger"    // some ships will be damaged
	GateUnload    GateTrouble = "unload"    // the cargo cannot jump
	GateUncertain GateTrouble = "uncertain" // the player does not know the stargates
)

// TaskKind is what a fleet does at a waypoint.
type TaskKind string

// The tasks of the original.
const (
	TaskTransport  TaskKind = "transport"
	TaskColonize   TaskKind = "colonize"
	TaskRemoteMine TaskKind = "remoteMine"
	TaskMerge      TaskKind = "merge"
	TaskScrap      TaskKind = "scrap"
	TaskLayMines   TaskKind = "layMines"
	TaskPatrol     TaskKind = "patrol"
	TaskRoute      TaskKind = "route"
	TaskTransfer   TaskKind = "transfer"
)

// Task is an order at a waypoint. The fields after Kind are for some kinds only.
type Task struct {
	Kind TaskKind `json:"kind"`
	// Transports of a TaskTransport has one entry for each cargo with an order.
	Transports []Transport `json:"transports"`
	// Years of a TaskLayMines is nil until another order.
	Years *int `json:"years"`
	// Range of a TaskPatrol is in light-years, nil for any enemy.
	Range *int `json:"range"`
	// Warp of a TaskPatrol is to intercept, nil when the fleet chooses.
	Warp *int `json:"warp"`
	// Player of a TaskTransfer is the ID of who gets the fleet.
	Player *int `json:"player"`
}

// TransportAction is what to do with one kind of cargo.
type TransportAction string

// The actions of the original.
const (
	LoadAll       TransportAction = "loadAll"
	UnloadAll     TransportAction = "unloadAll"
	LoadExactly   TransportAction = "loadExactly"
	UnloadExactly TransportAction = "unloadExactly"
	FillTo        TransportAction = "fillTo"  // Amount is a percentage of the hold
	WaitFor       TransportAction = "waitFor" // same, and the fleet waits for it
	LoadDunnage   TransportAction = "loadDunnage"
	SetAmountTo   TransportAction = "setAmountTo"
	SetWaypointTo TransportAction = "setWaypointTo"
)

// Transport is an order for one kind of cargo: "ironium", "boranium", "germanium", "colonists" or "fuel".
type Transport struct {
	Cargo  string          `json:"cargo"`
	Action TransportAction `json:"action"`
	Amount int             `json:"amount"` // kT, mg of fuel, or percent
}

// SeenFleet is what the player sees of the fleet of somebody else.
type SeenFleet struct {
	Mass   int     `json:"mass"` // kT, with the cargo
	Warp   int     `json:"warp"`
	Course *Course `json:"course"` // nil when it does not move
}

// Minefield is a circle on the map.
type Minefield struct {
	Point
	Owner  int    `json:"owner"`
	Number int    `json:"number"` // for each owner, like for the next ones
	Radius int    `json:"radius"`
	Type   string `json:"type"` // as the game names it
	// Technology is a part that lays such mines.
	Technology string `json:"technology"`
	Mines      int    `json:"mines"`
	// Decay is how many mines it loses in a year.
	Decay int `json:"decay"`
	// CanDetonate is true for the fields that the player can detonate, and Detonating when they will next year.
	CanDetonate bool `json:"canDetonate"`
	Detonating  bool `json:"detonating"`
}

// Packet is minerals thrown by a mass driver. The game shows as much of those of others.
type Packet struct {
	Point
	Owner       int      `json:"owner"`
	Number      int      `json:"number"`
	Warp        int      `json:"warp"`
	Destination int      `json:"destination"` // the ID of a planet
	Minerals    Minerals `json:"minerals"`
	Capacity    int      `json:"capacity"` // in kT, with what it has
}

// Salvage is minerals that a fleet left in space.
type Salvage struct {
	Point
	Owner    int      `json:"owner"` // of the fleet
	Number   int      `json:"number"`
	Minerals Minerals `json:"minerals"`
	Capacity int      `json:"capacity"` // in kT, with what it has
}

// Jettisoned is what the fleets of the player threw away at a place this year. They can take it back, but not the fuel.
type Jettisoned struct {
	Point
	Cargo Cargo `json:"cargo"`
}

// Wormhole is one end of a wormhole.
type Wormhole struct {
	Point
	// Owner and Number identify it in a Target. Nobody owns it.
	Owner  int `json:"owner"`
	Number int `json:"number"`
	// Destination is nil until the player went through the wormhole.
	Destination *Point `json:"destination"`
}

// Trader is a Mystery Trader.
type Trader struct {
	Point
	// Owner and Number identify it in a Target. Nobody owns it.
	Owner  int     `json:"owner"`
	Number int     `json:"number"`
	Warp   int     `json:"warp"`
	Course *Course `json:"course"`
	// Met tells that it took the minerals of the player already: it wants no more of them.
	Met bool `json:"met"`
}

// Scanner is what the scanners of the player see around a place.
type Scanner struct {
	Point
	Range       int `json:"range"`
	Penetrating int `json:"penetrating"` // sees planets, and fleets on planets
}
