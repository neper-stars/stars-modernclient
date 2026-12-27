// Package game describes the game as a player sees it, and the orders they give.
//
// It knows nothing of the files of the original game, nor of its limits: files
// are the business of package legacy, that will disappear with them. The JSON of
// these types is what the interface, and later neper and MCP, exchange.
package game

// Schema is the version of the JSON. Change it with the decoders in Elm.
const Schema = 8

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

	Players []Player `json:"players"`
	// Designs are the ships that the player can build or has.
	Designs    []Design    `json:"designs"`
	Planets    []Planet    `json:"planets"`
	Fleets     []Fleet     `json:"fleets"`
	Minefields []Minefield `json:"minefields"`
	Packets    []Packet    `json:"packets"`
	Salvages   []Salvage   `json:"salvages"`
	Wormholes  []Wormhole  `json:"wormholes"`
	Traders    []Trader    `json:"traders"`
	Scanners   []Scanner   `json:"scanners"`
}

// Player is somebody the player met, or the player.
type Player struct {
	ID   int    `json:"id"` // from 0, displayed as ID+1
	Name string `json:"name"`
	// Relation is what the player decided about them. It is Self for the player.
	Relation Relation `json:"relation"`
}

// Relation is how the player treats somebody.
type Relation string

// The relations.
const (
	Self    Relation = "self"
	Friend  Relation = "friend"
	Neutral Relation = "neutral"
	Enemy   Relation = "enemy"
)

// Design is a model of ship of the player.
type Design struct {
	ID   int    `json:"id"`
	Name string `json:"name"`
}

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

// Race is where the race of the player can live. A factor is nil when the race is immune to it.
type Race struct {
	Gravity     *Range `json:"gravity"`
	Temperature *Range `json:"temperature"`
	Radiation   *Range `json:"radiation"`
	// TerraformsAtOnce is true for the race that needs no time to terraform: only
	// the terraformed value of planets matters to it.
	TerraformsAtOnce bool `json:"terraformsAtOnce"`
}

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
	// Population is exact for the planets of the player, and approximate for others.
	Population int `json:"population"`
	// Value is what the planet is worth for the race of the player, in percent. Nil
	// for the planets that were never scanned, like Environment and Concentration.
	Value *int `json:"value"`
	// Terraformed is the planet after all the terraforming that the player can do
	// with their present technology.
	Terraformed   *Terraformed `json:"terraformed"`
	Environment   *Environment `json:"environment"`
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
}

// Installations are what the player built on a planet.
type Installations struct {
	Mines     int `json:"mines"`
	Factories int `json:"factories"`
	Defenses  int `json:"defenses"`
}

// Economy is what a planet of the player produces, and what it could.
type Economy struct {
	Resources     int `json:"resources"` // this year
	MaxPopulation int `json:"maxPopulation"`
	// MaxMines, MaxFactories and MaxDefenses are what the present population can operate.
	MaxMines     int `json:"maxMines"`
	MaxFactories int `json:"maxFactories"`
	MaxDefenses  int `json:"maxDefenses"`
	// Coverage is the share of the bombs that the defenses stop, from 0 to 1.
	Coverage float64 `json:"coverage"`
	// StarbaseDesign is the name of the design, empty without a starbase.
	StarbaseDesign string `json:"starbaseDesign"`
	// Packets is where the mass driver throws. Nil when it is not set.
	Packets *PacketTarget `json:"packets"`
	// Route is the ID of the planet where new fleets go.
	Route *int `json:"route"`
	// ResearchGetsLeftovers is true when production is served before research.
	ResearchGetsLeftovers bool         `json:"researchGetsLeftovers"`
	Queue                 []Production `json:"queue"`
}

// PacketTarget is the destination of the packets that a planet throws.
type PacketTarget struct {
	Planet int `json:"planet"` // an ID
	Warp   int `json:"warp"`
}

// Production is one line of the production queue.
type Production struct {
	Name string `json:"name"`
	// Auto is true for what is built each year, as much as possible up to Count.
	Auto  bool `json:"auto"`
	Count int  `json:"count"`
}

// Fleet is a fleet of the player, or one the player sees.
type Fleet struct {
	Point
	Owner  int    `json:"owner"`
	Number int    `json:"number"` // from 0 for each owner, displayed as Number+1
	Name   string `json:"name"`
	Ships  int    `json:"ships"`
	// Composition has one entry for each design of the fleet.
	Composition []Squadron `json:"composition"`
	// Busy is true for a fleet of the player that works where it is: it mines, lays
	// mines, patrols, or is being scrapped.
	Busy bool `json:"busy"`
	// Cargo is nil when the player does not know it.
	Cargo *Cargo `json:"cargo"`
	// Route is where a fleet of the player goes, without its present position.
	Route []Waypoint `json:"route"`
	// Seen is nil for the fleets of the player.
	Seen *SeenFleet `json:"seen"`
}

// Squadron is the ships of the same design in a fleet.
type Squadron struct {
	Design int `json:"design"` // an ID of Designs, for the fleets of the player
	// Class is nil when the player does not know the design.
	Class *ShipClass `json:"class"`
	Ships int        `json:"ships"`
}

// Cargo is what a fleet carries: minerals in kT, and its fuel in mg.
type Cargo struct {
	Minerals
	Colonists int `json:"colonists"` // people: 100 of them weigh 1 kT
	Fuel      int `json:"fuel"`
}

// Waypoint is a destination of a fleet of the player.
type Waypoint struct {
	Point
	Warp int `json:"warp"`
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
	Owner  int `json:"owner"`
	Radius int `json:"radius"`
}

// Packet is minerals thrown by a mass driver. The game shows as much of those of others.
type Packet struct {
	Point
	Owner       int      `json:"owner"`
	Warp        int      `json:"warp"`
	Destination int      `json:"destination"` // the ID of a planet
	Minerals    Minerals `json:"minerals"`
}

// Salvage is minerals that a fleet left in space.
type Salvage struct {
	Point
	Owner    int      `json:"owner"` // of the fleet
	Minerals Minerals `json:"minerals"`
}

// Wormhole is one end of a wormhole.
type Wormhole struct {
	Point
	// Destination is nil until the player went through the wormhole.
	Destination *Point `json:"destination"`
}

// Trader is a Mystery Trader.
type Trader struct {
	Point
	Warp   int     `json:"warp"`
	Course *Course `json:"course"`
}

// Scanner is what the scanners of the player see around a place.
type Scanner struct {
	Point
	Range       int `json:"range"`
	Penetrating int `json:"penetrating"` // sees planets, and fleets on planets
}
