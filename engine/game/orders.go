package game

import "errors"

// ErrInvalidOrder is returned for orders the game would not accept.
var ErrInvalidOrder = errors.New("invalid order")

// Submission is what a player sends at the end of their turn.
type Submission struct {
	// Schema is the version of the format that the client knows. The server refuses another one: it could understand
	// the orders in another way.
	Schema int     `json:"schema"`
	Orders []Order `json:"orders"`
}

// Order is one order of the list kept by the interface. Exactly one field is set.
//
// Research, Colonies, Settings, Production, Route, Rename, BattlePlan, UseBattlePlan and Relation say what the player wants, not what
// changes: the last one for the same planet, fleet, plan or player is enough. The others are done one after the other, before anything moves.
type Order struct {
	Research   *Research       `json:"research,omitempty"`
	Colonies   *Colonies       `json:"colonies,omitempty"`
	Settings   *PlanetSettings `json:"settings,omitempty"`
	Production *Queue          `json:"production,omitempty"`
	Route      *Route          `json:"route,omitempty"`
	Rename     *Rename         `json:"rename,omitempty"`
	Transfer   *CargoTransfer  `json:"transfer,omitempty"`
	Gift       *Gift           `json:"gift,omitempty"`
	Ships      *ShipTransfer   `json:"ships,omitempty"`
	Merge      *Merge          `json:"merge,omitempty"`
	Design     *DesignChange   `json:"design,omitempty"`
	// DeleteDesign also destroys all that was built with it.
	DeleteDesign *DesignID `json:"deleteDesign,omitempty"`

	BattlePlan *BattlePlanChange `json:"battlePlan,omitempty"`
	// DeleteBattlePlan is an ID. The fleets that use the plan get the one before it in the list.
	DeleteBattlePlan *int         `json:"deleteBattlePlan,omitempty"`
	UseBattlePlan    *PlanOfFleet `json:"useBattlePlan,omitempty"`

	Relation *Relationship `json:"relation,omitempty"`

	Message *Letter `json:"message,omitempty"`

	Detonate *Detonation `json:"detonate,omitempty"`
}

// Detonation says whether a minefield of the player detonates, next year and then each year.
type Detonation struct {
	Minefield  int  `json:"minefield"` // its number
	Detonating bool `json:"detonating"`
}

// Letter is a message to other players. They read it next year.
type Letter struct {
	// ID tells apart the messages that the player writes this year. Nobody else sees it.
	ID int `json:"id"`
	// To is a player, that can be the one who writes. It is nil for all the others.
	To *int `json:"to"`
	// Reply is the place, in the messages of the turn, of the one that it answers. The receiver does not know it.
	Reply *int   `json:"reply"`
	Text  string `json:"text"`
}

// Research changes the share of the resources for research, and its fields.
type Research struct {
	Percent int       `json:"percent"`
	Current TechField `json:"current"`
	Next    TechField `json:"next"` // can also be SameField or LowestField
}

// Colonies are the settings and the queue of the planets that the player will colonize or invade.
type Colonies struct {
	ResearchGetsLeftovers bool `json:"researchGetsLeftovers"`
	// Items are only automatic.
	Items []QueueItem `json:"items"`
}

// TechField is the name of a field of technology. Names and not numbers, so that
// a game can have other fields.
type TechField string

// The fields of the original game.
const (
	Energy        TechField = "energy"
	Weapons       TechField = "weapons"
	Propulsion    TechField = "propulsion"
	Construction  TechField = "construction"
	Electronics   TechField = "electronics"
	Biotechnology TechField = "biotechnology"
)

// What to research next, when it is not a given field.
const (
	SameField   TechField = "same"
	LowestField TechField = "lowest"
)

// PlanetSettings are all the settings of a planet but its queue.
type PlanetSettings struct {
	Planet int `json:"planet"` // an ID, like the others here
	// ResearchGetsLeftovers is true when the planet only gives to research what production leaves.
	ResearchGetsLeftovers bool `json:"researchGetsLeftovers"`
	// Route is the planet where new fleets go, nil when they stay.
	Route *int `json:"route"`
	// Packets is where the mass driver throws, nil for nowhere.
	Packets *PacketTarget `json:"packets"`
}

// Queue is the whole production queue of a planet.
type Queue struct {
	Planet int         `json:"planet"`
	Items  []QueueItem `json:"items"`
}

// QueueItem is one line of a queue. What was already spent for a product stays with it.
type QueueItem struct {
	Product
	// Auto is true for what is built each year, as much as possible up to Count.
	Auto  bool `json:"auto"`
	Count int  `json:"count"`
}

// Product is something that a planet can build.
type Product struct {
	Kind ProductKind `json:"kind"`
	// Design is the ID of the design of a ProductShip or of a ProductStarbase.
	Design int `json:"design"`
}

// ProductKind is what a planet builds.
type ProductKind string

// The products of the original game.
const (
	ProductMine            ProductKind = "mine"
	ProductFactory         ProductKind = "factory"
	ProductDefense         ProductKind = "defense"
	ProductAlchemy         ProductKind = "alchemy"
	ProductTerraforming    ProductKind = "terraforming"
	ProductMinTerraforming ProductKind = "minTerraforming" // only automatic
	ProductMaxTerraforming ProductKind = "maxTerraforming" // only automatic
	ProductGenesisDevice   ProductKind = "genesisDevice"
	ProductIronium         ProductKind = "ironiumPacket"
	ProductBoranium        ProductKind = "boraniumPacket"
	ProductGermanium       ProductKind = "germaniumPacket"
	ProductMixedPacket     ProductKind = "mixedPacket"
	ProductScanner         ProductKind = "scanner"
	ProductShip            ProductKind = "ship"
	ProductStarbase        ProductKind = "starbase"
	// ProductUnknown is for what this version does not know. It cannot be ordered.
	ProductUnknown ProductKind = "unknown"
)

// Route is where a fleet goes and what it does there.
type Route struct {
	Fleet int `json:"fleet"` // the number of a fleet of the player, like the others here
	// Here is the task where the fleet is now, done before it leaves. Nil for none.
	Here *Task `json:"here"`
	Legs []Leg `json:"legs"`
	// Repeat is true when the fleet starts again at the end.
	Repeat bool `json:"repeat"`
}

// Leg is the flight to one waypoint, and the task there.
type Leg struct {
	To   Target `json:"to"`
	Warp int    `json:"warp"` // 0 with a stargate
	// Stargate is true when the fleet jumps instead of flying.
	Stargate bool  `json:"stargate"`
	Task     *Task `json:"task"`
}

// Target is where a fleet goes. It follows what moves.
type Target struct {
	Kind TargetKind `json:"kind"`
	// Owner and Number identify it. Planets have no Owner here, and a place has none of them.
	Owner  int `json:"owner"`
	Number int `json:"number"`
	// Point is only read for a TargetSpace: the others are where they are.
	Point
}

// TargetKind is the kind of a Target.
type TargetKind string

// The targets.
const (
	TargetSpace     TargetKind = "space"
	TargetPlanet    TargetKind = "planet"
	TargetFleet     TargetKind = "fleet"
	TargetMinefield TargetKind = "minefield"
	TargetPacket    TargetKind = "packet"
	TargetSalvage   TargetKind = "salvage"
	TargetWormhole  TargetKind = "wormhole"
	TargetTrader    TargetKind = "trader"
)

// Rename gives a name to a fleet.
type Rename struct {
	Fleet int    `json:"fleet"`
	Name  string `json:"name"`
}

// CargoTransfer moves cargo between a fleet and a planet, another fleet, a mineral packet or a salvage at the same place.
// With a TargetSpace, the fleet throws it away.
type CargoTransfer struct {
	Fleet int    `json:"fleet"`
	With  Target `json:"with"`
	// Load is what the fleet takes. Negative amounts are what it gives.
	Load Cargo `json:"load"`
}

// Gift gives minerals of a planet to a fleet of another player in orbit. What the fleet cannot hold stays on the planet.
type Gift struct {
	Planet   int      `json:"planet"`
	To       Target   `json:"to"`
	Minerals Minerals `json:"minerals"`
}

// ShipTransfer moves ships to another fleet at the same place, with their share of the cargo.
type ShipTransfer struct {
	From int `json:"from"`
	// To can be a new fleet: it has the lowest number that no fleet of the player has, and the same route.
	To    int     `json:"to"`
	Ships []Moved `json:"ships"`
}

// Moved is some ships of a design.
type Moved struct {
	Design int `json:"design"`
	Ships  int `json:"ships"`
}

// Merge moves all the ships of other fleets into one. They must be at the same place.
type Merge struct {
	Into   int   `json:"into"`
	Fleets []int `json:"fleets"`
}
