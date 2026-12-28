package game

// BattleSide is how many squares the battle board has in each direction.
const BattleSide = 10

// Battle is a battle of the last year that the player recorded.
type Battle struct {
	Point
	ID int `json:"id"`
	// Planet is nil in space.
	Planet *int `json:"planet"`
	// Sides is how many players fought.
	Sides  int    `json:"sides"`
	Ours   Forces `json:"ours"`
	Theirs Forces `json:"theirs"`
	// Classes are the ships of all sides, without starbases.
	Classes []ClassCount `json:"classes"`

	// Tokens are all that fought, as they were before the first of the Phases.
	Tokens []Token       `json:"tokens"`
	Phases []BattlePhase `json:"phases"`
}

// Forces are those of the player in a battle, or those of all the others.
type Forces struct {
	// Units include the starbase.
	Units    int  `json:"units"`
	Dead     int  `json:"dead"`
	Starbase bool `json:"starbase"`
}

// ClassCount is how many ships of a class there are.
type ClassCount struct {
	Class ShipClass `json:"class"`
	Ships int       `json:"ships"`
}

// Token is what moves on the battle board: the ships of a fleet with the same design, or a starbase.
type Token struct {
	Owner int `json:"owner"`
	// Design is the ID of a design of the owner, or of one of their starbases, last year.
	Design   int  `json:"design"`
	Starbase bool `json:"starbase"`
	// Name and Hull are those of the design.
	Name string `json:"name"`
	Hull string `json:"hull"`
	// Class is nil for a starbase.
	Class  *ShipClass `json:"class"`
	Square Square     `json:"square"`

	Initiative int `json:"initiative"`
	// Moves is how far it goes in a round, in quarters of a square. It is 0 for a starbase.
	Moves   int `json:"moves"`
	Jamming int `json:"jamming"` // percent

	Primary   Prey   `json:"primary"`
	Secondary Prey   `json:"secondary"`
	Tactic    Tactic `json:"tactic"`
	// ToLeave is how many squares it still has to fly to leave the battle, when it disengages.
	ToLeave int `json:"toLeave"`

	State TokenState `json:"state"`
}

// Square is one of the battle board. Y grows towards the bottom.
type Square struct {
	X int `json:"x"`
	Y int `json:"y"`
}

// TokenState is what is left of a token. The numbers are for all its ships.
type TokenState struct {
	Ships   int `json:"ships"` // 0 when it is destroyed
	Armor   int `json:"armor"`
	Shields int `json:"shields"`
	// Damaged is how many of the ships have damage, and Damage how much of the armor of each of these is gone, in percent.
	Damaged int `json:"damaged"`
	Damage  int `json:"damage"`
}

// BattlePhase is what one token does: it moves, leaves, or fires once.
type BattlePhase struct {
	Round int `json:"round"` // from 1
	// Token is the place in Tokens of the one that acts.
	Token int `json:"token"`
	// Square is where the token is now, and nil when it left the battle.
	Square  *Square `json:"square"`
	Tactic  Tactic  `json:"tactic"`
	ToLeave int     `json:"toLeave"`
	// Attack is nil when the token does not fire.
	Attack *Attack `json:"attack"`
	// Changes are the tokens that are not as they were in the phase before, after the attack.
	Changes []TokenChange `json:"changes"`
}

// Attack is what a token does with one of its weapons.
type Attack struct {
	// Target is the place in Tokens of the first one that is hit. What the other ones lose is counted too.
	Target int `json:"target"`
	// Shields and Armor are what the attack destroyed.
	Shields int `json:"shields"`
	Armor   int `json:"armor"`
	Killed  int `json:"killed"` // ships
	// Deflected is empty for a beam, or when all the torpedoes hit.
	Deflected Deflected `json:"deflected"`
	Shots     []Shot    `json:"shots"`
}

// Deflected is how many torpedoes missed.
type Deflected string

// What the original tells of them.
const (
	NoneDeflected Deflected = ""
	SomeDeflected Deflected = "some"
	AllDeflected  Deflected = "all"
)

// Shot is what a token receives of an attack.
type Shot struct {
	Token  int    `json:"token"`
	Weapon Weapon `json:"weapon"`
	// Hit is false when no torpedo went through.
	Hit bool `json:"hit"`
	// Kills is true when it destroys at least one ship.
	Kills bool `json:"kills"`
}

// Weapon is how a shot looks.
type Weapon string

// The original draws weak and strong beams in two colors.
const (
	Beam       Weapon = "beam"
	StrongBeam Weapon = "strongBeam"
	Torpedo    Weapon = "torpedo"
)

// TokenChange is what is left of a token now.
type TokenChange struct {
	// Token is a place in Tokens.
	Token int `json:"token"`
	TokenState
}
