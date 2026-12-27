package legacy

import (
	"fmt"
	"slices"

	"github.com/neper-stars/houston/orders"

	"github.com/neper-stars/stars-modernclient/engine/game"
)

// The fields of technology, by their number in the files.
var fields = []game.TechField{
	game.Energy, game.Weapons, game.Propulsion, game.Construction, game.Electronics, game.Biotechnology,
}

// What the files have after the fields, for the next research.
var nextFields = append(slices.Clone(fields), game.SameField, game.LowestField)

// Compile writes the order file (.x) of a turn. It is marked as submitted.
//
// The registration of the player is left empty: stars-host ignores it. The original
// game would treat the player as a cheater.
func Compile(turn []byte, list []game.Order) (file []byte, err error) {
	defer recoverInvalid(&err)
	f, err := orders.New(turn, orders.Registration{})
	if err != nil {
		return nil, fmt.Errorf("%w: turn: %w", ErrInvalidFile, err)
	}
	for i, o := range list {
		if err := add(f, o); err != nil {
			return nil, fmt.Errorf("%w: order %d: %w", game.ErrInvalidOrder, i+1, err)
		}
	}
	file, err = f.Bytes()
	if err != nil {
		return nil, fmt.Errorf("%w: %w", game.ErrInvalidOrder, err)
	}
	if err := orders.Check(file, turn); err != nil {
		return nil, fmt.Errorf("%w: %w", game.ErrInvalidOrder, err)
	}
	return file, nil
}

func add(f *orders.File, o game.Order) error {
	switch {
	case o.Research != nil:
		current := slices.Index(fields, o.Research.Current)
		if current < 0 {
			return fmt.Errorf("unknown field of research %q", o.Research.Current)
		}
		next := slices.Index(nextFields, o.Research.Next)
		if next < 0 {
			return fmt.Errorf("unknown next field of research %q", o.Research.Next)
		}
		return f.Research(o.Research.Percent, current, next)
	default:
		return fmt.Errorf("unknown kind of order")
	}
}
