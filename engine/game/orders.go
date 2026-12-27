package game

import "errors"

// ErrInvalidOrder is returned for orders the game would not accept.
var ErrInvalidOrder = errors.New("invalid order")

// Order is one order of the list kept by the interface. Exactly one field is set.
type Order struct {
	Research *Research `json:"research,omitempty"`
}

// Research changes the share of the resources for research, and its fields.
type Research struct {
	Percent int       `json:"percent"`
	Current TechField `json:"current"`
	Next    TechField `json:"next"` // can also be SameField or LowestField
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
