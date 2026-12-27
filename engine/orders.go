package engine

import (
	"fmt"

	"github.com/neper-stars/houston/orders"
)

// Order is one order of the list kept by the interface. Exactly one field is set.
type Order struct {
	Research *Research `json:"research,omitempty"`
}

// Research changes the share of the resources for research, and its fields (0 to 5).
// Next can also be 6 (same field) or 7 (lowest field).
type Research struct {
	Percent int `json:"percent"`
	Current int `json:"current"`
	Next    int `json:"next"`
}

// Compile writes the order file (.x) of a turn. It is marked as submitted.
//
// The registration comes from an earlier order file of the player. Without one
// (nil), it is left empty in the file: something else must write it before the
// game reads the file. The game executes orders with an empty registration, but
// treats the player as a cheater from then on (checked by tests/original).
func Compile(turn []byte, list []Order, registrationFile []byte) (file []byte, err error) {
	defer recoverInvalid(&err)
	var registration orders.Registration
	if registrationFile != nil {
		registration, err = orders.RegistrationFromOrderFile(registrationFile)
		if err != nil {
			return nil, fmt.Errorf("%w: registration: %w", ErrInvalidFile, err)
		}
	}
	f, err := orders.New(turn, registration)
	if err != nil {
		return nil, fmt.Errorf("%w: turn: %w", ErrInvalidFile, err)
	}
	for i, o := range list {
		if err := o.add(f); err != nil {
			return nil, fmt.Errorf("%w: order %d: %w", ErrInvalidOrder, i+1, err)
		}
	}
	file, err = f.Bytes()
	if err != nil {
		return nil, fmt.Errorf("%w: %w", ErrInvalidOrder, err)
	}
	if err := orders.Check(file, turn); err != nil {
		return nil, fmt.Errorf("%w: %w", ErrInvalidOrder, err)
	}
	return file, nil
}

func (o Order) add(f *orders.File) error {
	switch {
	case o.Research != nil:
		return f.Research(o.Research.Percent, o.Research.Current, o.Research.Next)
	default:
		return fmt.Errorf("unknown kind of order")
	}
}
