package game

// BattlePlan tells the fleets that use it how to fight.
type BattlePlan struct {
	// ID is unique among the plans of a player this year. Another plan can have it after a deletion, or next year.
	ID int `json:"id"`
	Strategy
	// Permanent is true for the plan that the player can neither rename nor delete: it is the one of the new fleets.
	Permanent bool `json:"permanent"`
}

// Strategy is what the player chooses in a battle plan.
type Strategy struct {
	Name string `json:"name"`
	// The ships fight those of the Primary kind, then those of the Secondary one.
	Primary   Prey   `json:"primary"`
	Secondary Prey   `json:"secondary"`
	Tactic    Tactic `json:"tactic"`
	Attack    Foes   `json:"attack"`
	// Player is the ID of the one to attack for OnePlayer, and nil for the others.
	Player *int `json:"player"`
	// DumpCargo is true when the fleet drops its cargo before it fights.
	DumpCargo bool `json:"dumpCargo"`
}

// Prey is a kind of ships to shoot at.
type Prey string

// The kinds of the original.
const (
	NoPrey            Prey = "none"
	AnyPrey           Prey = "any"
	Starbases         Prey = "starbase"
	ArmedShips        Prey = "armedShips"
	BombersFreighters Prey = "bombersFreighters"
	UnarmedShips      Prey = "unarmedShips"
	FuelTransports    Prey = "fuelTransports"
	Freighters        Prey = "freighters"
)

// Tactic is how the ships move in a battle.
type Tactic string

// The tactics of the original.
const (
	Disengage             Tactic = "disengage"
	DisengageIfChallenged Tactic = "disengageIfChallenged"
	MinimizeDamageToSelf  Tactic = "minimizeDamageToSelf"
	MaximizeNetDamage     Tactic = "maximizeNetDamage"
	MaximizeDamageRatio   Tactic = "maximizeDamageRatio"
	MaximizeDamage        Tactic = "maximizeDamage"
)

// Foes are the players to attack.
type Foes string

// The choices of the original.
const (
	Nobody             Foes = "nobody"
	Enemies            Foes = "enemies"
	NeutralsAndEnemies Foes = "neutralsAndEnemies"
	Everyone           Foes = "everyone"
	OnePlayer          Foes = "player"
)

// BattlePlanRules are the limits of battle plans.
type BattlePlanRules struct {
	Most int `json:"most"`
	// NameLength is in bytes.
	NameLength int `json:"nameLength"`
	// Foes are the IDs of the players that a plan can attack, even those that the player never met. It is empty in a game
	// without other humans: everyone is an enemy, and there is nothing to choose.
	Foes []int `json:"foes"`
}

// BattlePlanChange replaces a plan, or adds one with an ID that no plan has.
type BattlePlanChange struct {
	ID int `json:"id"`
	Strategy
}

// PlanOfFleet is the battle plan that a fleet follows.
type PlanOfFleet struct {
	Fleet int `json:"fleet"`
	Plan  int `json:"plan"`
}
