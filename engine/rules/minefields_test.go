package rules_test

import (
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"github.com/neper-stars/stars-modernclient/engine/game"
	"github.com/neper-stars/stars-modernclient/engine/rules"
)

func TestDecay(t *testing.T) {
	at := func(x int) game.Planet { return game.Planet{Point: game.Point{X: x}} }
	near, many := []game.Planet{at(0), at(20), at(21)}, make([]game.Planet, 60)
	for name, c := range map[string]struct {
		mines      int
		planets    []game.Planet
		expert     bool
		onlyStops  bool
		detonating bool
		want       int
	}{
		"in space":             {1000, nil, false, false, false, 20},
		"two planets inside":   {400, near, false, false, false, 40},
		"of an expert":         {400, near, true, false, false, 16},
		"detonating":           {400, near, true, false, true, 116},
		"many planets":         {1000, many, false, false, false, 500},
		"detonating with many": {1000, many, true, false, true, 750},
		"small":                {100, nil, false, false, false, 10},
		"small speed bump":     {50, nil, false, true, false, 2},
	} {
		field := game.Minefield{Mines: c.mines, Detonating: c.detonating}
		assert.Equal(t, c.want, rules.Decay(&field, c.planets, c.expert, c.onlyStops), name)
	}
}

func TestDetonate(t *testing.T) {
	turn := &game.Turn{Player: 1, Minefields: []game.Minefield{
		{Owner: 0, Number: 3, Mines: 400, CanDetonate: true},
		{Owner: 1, Number: 3, Mines: 400, CanDetonate: true},
		{Owner: 1, Number: 4, Mines: 400},
	}}
	order := func(number int, detonating bool) []game.Order {
		return []game.Order{{Detonate: &game.Detonation{Minefield: number, Detonating: detonating}}}
	}
	changes, err := rules.Preview(turn, order(3, true))
	require.NoError(t, err)
	assert.False(t, changes.Minefields[0].Detonating)
	assert.True(t, changes.Minefields[1].Detonating)
	assert.Equal(t, 108, changes.Minefields[1].Decay)
	assert.False(t, turn.Minefields[1].Detonating, "the turn stays as it is")

	for _, number := range []int{2, 4} {
		_, err := rules.Preview(turn, order(number, true))
		assert.ErrorIs(t, err, game.ErrInvalidOrder)
	}
}
