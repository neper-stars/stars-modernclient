package game

// Design is a model of ship or of starbase. The numbers are for one of them.
type Design struct {
	// ID is unique among the ships, or the starbases, of a player.
	ID int `json:"id"`
	// Owner is an ID of Players.
	Owner int `json:"owner"`
	// Slots are nil when the player only knows the hull, and the numbers but the mass are those of the hull alone.
	Blueprint
	// Class is nil for the hulls that this version does not know.
	Class *ShipClass `json:"class"`
	// Cost is what the player would pay for one now, where there is no starbase yet.
	Cost Cost `json:"cost"`
	Mass int  `json:"mass"` // kT, empty
	// FuelCapacity is in mg, and CargoCapacity in kT.
	FuelCapacity  int `json:"fuelCapacity"`
	CargoCapacity int `json:"cargoCapacity"`
	Armor         int `json:"armor"`
	Shields       int `json:"shields"`
	// Rating is how strong it is in battle, 0 for the unarmed ones.
	Rating int `json:"rating"`
	// Jamming is the share of the torpedoes that miss because of it, in percent.
	Jamming    int `json:"jamming"`
	Initiative int `json:"initiative"`
	// Moves is how far it goes in a round of battle, in quarters of a square.
	Moves int `json:"moves"`
	// Scanner is nil when it sees nothing around it.
	Scanner *DesignScanner `json:"scanner"`
	// Robots is how much it mines, in the unit of a mine. Mines is how many it lays in a year, and Sweeps how many it
	// can remove.
	Robots int `json:"robots"`
	Mines  int `json:"mines"`
	Sweeps int `json:"sweeps"`
	// Cloak is in the unit of the game: more units for each kT hide a fleet better. CloakPercent is for a ship alone.
	Cloak        int `json:"cloak"`
	CloakPercent int `json:"cloakPercent"`
	// Colonizes is true with a colonization module.
	Colonizes bool `json:"colonizes"`
	// Jumps is true for a ship that needs no stargate where it leaves.
	Jumps bool `json:"jumps"`
	// Tanker is true for the ships that make fuel while they fly.
	Tanker bool `json:"tanker"`
	// Engine is nil without any.
	Engine *Engine `json:"engine"`
	// MaxPopulation is how many colonists live in this starbase, for a race that does. Otherwise it is 0.
	MaxPopulation int `json:"maxPopulation"`

	// Existing is how many there are now, of all that were Built.
	Existing int `json:"existing"`
	Built    int `json:"built"`
	// Received is true for the ships that somebody else gave: the player cannot build them.
	Received bool `json:"received"`
	// Permanent is true for the design that the player can neither change nor delete.
	Permanent bool `json:"permanent"`
}

// Blueprint is what the player chooses in the ship designer.
type Blueprint struct {
	Name string `json:"name"`
	// Hull is the name of a technology that has a Hull.
	Hull string `json:"hull"`
	// Picture is one of those of the hull, from 0.
	Picture int `json:"picture"`
	// Slots are those of the hull, in the same order.
	Slots []Fitting `json:"slots"`
}

// Fitting is what a slot holds: Count times the technology with the name Part. Both are zero in an empty slot.
type Fitting struct {
	Part  string `json:"part"`
	Count int    `json:"count"`
}

// Engine is what propels a ship.
type Engine struct {
	// Count is how many of them there are, out of the Needed ones.
	Count  int `json:"count"`
	Needed int `json:"needed"`
	// Burns is the fuel for each warp, from 0, in percent of what the mass and the distance would need.
	Burns []int `json:"burns"`
	// Steady is true for the engines that are not slowed down to reach a warp that burns nothing.
	Steady bool `json:"steady"`
	// Safe is true for those that can fly at the fastest warp without danger.
	Safe bool `json:"safe"`
}

// DesignScanner has ranges in light-years.
type DesignScanner struct {
	Normal      int `json:"normal"`
	Penetrating int `json:"penetrating"`
	// Cloaks is how much of the cloak of the others still works against it, in percent.
	Cloaks int `json:"cloaks"`
}

// DesignRules are the limits of the designs, and what the race of the player changes in all of them.
type DesignRules struct {
	// Ships and Starbases are how many designs the player can have. Their IDs are below that.
	Ships     int `json:"ships"`
	Starbases int `json:"starbases"`
	// NameLength is in bytes, and Pictures is how many each hull has.
	NameLength int `json:"nameLength"`
	Pictures   int `json:"pictures"`
	// InLine is the most ships that one line of a queue can have.
	InLine int `json:"inLine"`

	// These are percents. ArmorLoss is for the parts that are armor.
	ArmorLoss        int `json:"armorLoss"`
	ShieldBonus      int `json:"shieldBonus"`
	StarbaseDiscount int `json:"starbaseDiscount"`
	// ScannerFactor multiplies the normal ranges.
	ScannerFactor int `json:"scannerFactor"`
}

// PartKind tells which slots can hold a part.
type PartKind string

// The kinds of parts, in the order of the game.
const (
	EnginePart     PartKind = "engine"
	ScannerPart    PartKind = "scanner"
	ShieldPart     PartKind = "shield"
	ArmorPart      PartKind = "armor"
	BeamPart       PartKind = "beam"
	TorpedoPart    PartKind = "torpedo"
	BombPart       PartKind = "bomb"
	MiningPart     PartKind = "mining"
	MineLayerPart  PartKind = "mineLayer"
	OrbitalPart    PartKind = "orbital"
	ElectricalPart PartKind = "electrical"
	MechanicalPart PartKind = "mechanical"
)

// Hull is a technology that designs are based on.
type Hull struct {
	Starbase bool       `json:"starbase"`
	Class    *ShipClass `json:"class"`
	Slots    []Slot     `json:"slots"`
	// Hold is where the cargo or the space dock is drawn, nil without any.
	Hold *Area `json:"hold"`
	// Dock is the mass of the ships that a starbase can build, in kT: 0 for none, and nil without limit.
	Dock *int `json:"dock"`
	// Refuses are the parts that it cannot have, by name, whatever its slots. The text is what the game says about it,
	// empty when it does not even propose the part.
	Refuses map[string]string `json:"refuses"`

	Cost          Cost `json:"cost"` // of the hull alone, in a design
	FuelCapacity  int  `json:"fuelCapacity"`
	CargoCapacity int  `json:"cargoCapacity"`
	Armor         int  `json:"armor"`
	Initiative    int  `json:"initiative"`
	// Cloak and Scanner are what the race of the player adds to it.
	Cloak         int            `json:"cloak"`
	Scanner       *DesignScanner `json:"scanner"`
	Tanker        bool           `json:"tanker"`
	MaxPopulation int            `json:"maxPopulation"`
	// MineFactor multiplies the mines that it lays.
	MineFactor int `json:"mineFactor"`
	// JammingLoss is how much weaker the jammers are on it, in percent.
	JammingLoss int `json:"jammingLoss"`
}

// Slot is where a hull holds parts, all the same.
type Slot struct {
	// X and Y are on the schematic, in halves of the side of a slot.
	X int `json:"x"`
	Y int `json:"y"`
	// Kinds are those that it accepts.
	Kinds []PartKind `json:"kinds"`
	// Count is the most that it holds. All are needed when it is Required.
	Count    int  `json:"count"`
	Required bool `json:"required"`
}

// Area is on the schematic of a hull, in the unit of Slot.
type Area struct {
	X      int `json:"x"`
	Y      int `json:"y"`
	Width  int `json:"width"`
	Height int `json:"height"`
}

// Part is a technology that a slot can hold, with what one of them brings to a design.
type Part struct {
	Kind PartKind `json:"kind"`
	Cost Cost     `json:"cost"` // in a design

	Armor         int         `json:"armor,omitempty"`
	Shields       int         `json:"shields,omitempty"`
	FuelCapacity  int         `json:"fuelCapacity,omitempty"`
	CargoCapacity int         `json:"cargoCapacity,omitempty"`
	Cloak         int         `json:"cloak,omitempty"`
	Jamming       int         `json:"jamming,omitempty"`
	Initiative    int         `json:"initiative,omitempty"`
	Thrust        int         `json:"thrust,omitempty"` // in eighths of a square of battle
	Robots        int         `json:"robots,omitempty"`
	Mines         int         `json:"mines,omitempty"`
	Colonizes     bool        `json:"colonizes,omitempty"`
	Jumps         bool        `json:"jumps,omitempty"`
	Detectors     int         `json:"detectors,omitempty"`
	Scanner       *PartRanges `json:"scanner,omitempty"`
	Engine        *PartEngine `json:"engine,omitempty"`
	Weapon        *PartWeapon `json:"weapon,omitempty"`
	// Capacitor is how much stronger it makes the beams, in percent.
	Capacitor int `json:"capacitor,omitempty"`
}

// PartRanges are those of a scanner, in light-years.
type PartRanges struct {
	Normal      int `json:"normal"`
	Penetrating int `json:"penetrating"`
}

// PartEngine is like Engine.
type PartEngine struct {
	Burns  []int `json:"burns"`
	Steady bool  `json:"steady"`
	Safe   bool  `json:"safe"`
	// BattleWarp is the speed that counts in a battle.
	BattleWarp int `json:"battleWarp"`
}

// PartWeapon is a beam, a torpedo or a bomb.
type PartWeapon struct {
	Power int `json:"power"`
	Range int `json:"range"`
	// SweepRange is how far it removes mines, nil when it does not.
	SweepRange *int `json:"sweepRange"`
	// Sapper is true for the beams that only damage shields.
	Sapper bool `json:"sapper"`
}

// DesignID tells the designs of the player apart: a ship and a starbase can have the same number.
type DesignID struct {
	Starbase bool `json:"starbase"`
	Number   int  `json:"number"`
}

// DesignChange makes a design, or replaces one when none of them exists. It can be built the same year.
type DesignChange struct {
	DesignID
	Blueprint
}
