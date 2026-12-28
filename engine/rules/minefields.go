package rules

import (
	"fmt"
	"slices"

	"github.com/neper-stars/stars-modernclient/engine/game"
)

// The decay of minefields, in percents of the mines. (DrawMineSurvey in mineui.c.)
const (
	leastDecay     = 2
	mostDecay      = 50
	decayPerPlanet = 4 // 1 for the experts
	detonation     = 25
	leastMines     = 10 // but not for the fields that only stop fleets
)

// Decay is how many mines a field loses in a year. The expert is the race that detonates its fields, and the fields that
// only stop fleets keep more of their mines.
func Decay(field *game.Minefield, planets []game.Planet, expert, onlyStops bool) int {
	percent := decayPerPlanet
	if expert {
		percent = 1
	}
	inside := 0
	for _, p := range planets {
		dx, dy := p.X-field.X, p.Y-field.Y
		if dx*dx+dy*dy <= field.Mines {
			inside++
		}
	}
	percent = min(mostDecay, percent*inside+leastDecay)
	if field.Detonating {
		percent += detonation
	}
	lost := max(field.Mines*percent/100, percent)
	if !onlyStops {
		lost = max(lost, leastMines)
	}
	return lost
}

func (w *world) detonate(order *game.Detonation) error {
	i := slices.IndexFunc(w.Minefields, func(m game.Minefield) bool { return m.Owner == w.Player && m.Number == order.Minefield })
	if i < 0 {
		return fmt.Errorf("minefield %d is not one of the player", order.Minefield)
	}
	field := &w.Minefields[i]
	if !field.CanDetonate {
		return fmt.Errorf("minefield %d cannot detonate", order.Minefield)
	}
	field.Detonating = order.Detonating
	field.Decay = Decay(field, w.Planets, true, false)
	return nil
}
