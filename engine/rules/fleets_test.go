package rules

import (
	"testing"

	"github.com/stretchr/testify/assert"

	"github.com/neper-stars/stars-modernclient/engine/game"
)

// The numbers are those of the original.
func TestGateDamage(t *testing.T) {
	gate := func(mass, reach int) *game.Stargate { return &game.Stargate{Mass: &mass, Range: &reach} }
	small, heavy, open := gate(100, 250), gate(300, 500), &game.Stargate{}
	const never = -1
	for _, c := range []struct {
		in, out              *game.Stargate
		distance, mass, want int
	}{
		{small, small, 250, 100, 0},
		{small, small, 250, 150, 23},
		{small, small, 0, 499, 100}, // no ship survives, but nothing forbids the jump
		{small, small, 0, 500, never},
		{small, small, 1250, 100, never},
		{small, heavy, 500, 100, 25},
		{heavy, small, 500, 100, 0},
		{open, open, 8000, 5000, 0},
	} {
		damage, possible := gateDamage(c.in, c.out, c.distance, c.mass)
		if !possible {
			damage = never
		}
		assert.Equal(t, c.want, damage, "%d light-years, %d kT", c.distance, c.mass)
	}
}
