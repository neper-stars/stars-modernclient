package host_test

import (
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"github.com/neper-stars/stars-modernclient/engine/game"
	"github.com/neper-stars/stars-modernclient/engine/rules"
)

// The decay is what the turn says, also when the field detonates.
func TestDetonate(t *testing.T) {
	p := newParty(t, "demolition")
	standard := func(turn *game.Turn) game.Minefield {
		for _, m := range turn.Minefields {
			if m.CanDetonate {
				assert.Equal(t, "Standard", m.Type)
				return m
			}
		}
		t.Fatal("no field to detonate")
		return game.Minefield{}
	}
	before := standard(p.turn(t))
	assert.False(t, before.Detonating)

	for _, detonating := range []bool{true, false} {
		order := game.Order{Detonate: &game.Detonation{Minefield: before.Number, Detonating: detonating}}
		changes, err := rules.Preview(p.turn(t), []game.Order{order})
		require.NoError(t, err)
		promised := standard(&game.Turn{Minefields: changes.Minefields})
		assert.Equal(t, detonating, promised.Detonating)

		after := standard(p.play(t, order))
		assert.Equal(t, detonating, after.Detonating)
		assert.Equal(t, promised.Mines-promised.Decay, after.Mines)
	}
}
