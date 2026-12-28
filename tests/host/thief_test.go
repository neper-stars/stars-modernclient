package host_test

import (
	"strings"
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"github.com/neper-stars/stars-modernclient/engine/game"
	"github.com/neper-stars/stars-modernclient/engine/legacy"
	"github.com/neper-stars/stars-modernclient/engine/rules"
)

// The game of testdata/thief, made by the command newgame.
const (
	thief    = 0
	traveler = 1

	pickpockets = 3 // of the thief, two ships at the homeworld of the traveler
	perseus     = 91
	barNone     = 115 // the other planet of the traveler
	redStorm    = 101 // the homeworld of the thief, without a stargate

	// The fleets of the traveler
	peepingTom = 0
	defender   = 2
	privateer  = 3 // with 100 kT of ironium and 500 colonists
)

func at(p game.Planet) game.Target {
	return game.Target{Kind: game.TargetPlanet, Number: p.ID, Point: p.Point}
}

func jump(fleet int, to game.Planet) game.Order {
	return game.Order{Route: &game.Route{Fleet: fleet, Legs: []game.Leg{{To: at(to), Stargate: true}}}}
}

func told(turn *game.Turn, text string) bool {
	for _, m := range turn.Messages {
		if strings.Contains(m.Text, text) {
			return true
		}
	}
	return false
}

// gateTo is what the page says of a jump.
func gateTo(t *testing.T, turn *game.Turn, orders []game.Order, number int) game.GateTrouble {
	t.Helper()
	changes, err := rules.Preview(turn, orders)
	require.NoError(t, err)
	for _, f := range changes.Fleets {
		if f.Number == number {
			return f.Route[0].Gate
		}
	}
	require.Fail(t, "the fleet does not change")
	return ""
}

func TestTheft(t *testing.T) {
	p := newParty(t, "thief")
	before := p.turn(t)
	seen := func(turn *game.Turn) *game.Fleet {
		for i, f := range turn.Fleets {
			if f.Owner == traveler && f.Number == privateer {
				return &turn.Fleets[i]
			}
		}
		return nil
	}
	victim := seen(before)
	require.NotNil(t, victim)
	require.NotNil(t, victim.Cargo, "the scanner shows it")
	assert.Equal(t, game.Minerals{Ironium: 100}, victim.Cargo.Minerals)

	steal := func(cargo game.Cargo) []game.Order {
		with := game.Target{Kind: game.TargetFleet, Owner: traveler, Number: privateer}
		return []game.Order{{Transfer: &game.CargoTransfer{Fleet: pickpockets, With: with, Load: cargo}}}
	}
	for _, tooMuch := range []game.Cargo{{Minerals: game.Minerals{Ironium: 101}}, {Minerals: game.Minerals{Boranium: 1}}, {Fuel: 1}, {Colonists: 100}} {
		_, err := legacy.Compile(p.read(t, "game.xy"), p.read(t, "game.m1"), steal(tooMuch))
		assert.ErrorIs(t, err, game.ErrInvalidOrder, tooMuch)
	}

	orders := steal(game.Cargo{Minerals: game.Minerals{Ironium: 60}})
	promised, err := rules.Preview(before, orders)
	require.NoError(t, err)
	p.give(t, traveler, nil)
	after := p.play(t, orders...)
	assert.Equal(t, 60, fleet(after, pickpockets).Cargo.Ironium)
	assert.Equal(t, 40, fleet(p.turnOf(t, traveler), privateer).Cargo.Ironium)
	assert.Equal(t, 500, fleet(p.turnOf(t, traveler), privateer).Cargo.Colonists)
	assert.Equal(t, 40, seen(after).Cargo.Ironium)
	for _, f := range promised.Fleets {
		if f.Owner == traveler {
			assert.Equal(t, 40, f.Cargo.Ironium, "also in the preview")
		} else {
			assert.Equal(t, 60, f.Cargo.Ironium)
		}
	}
	assert.Len(t, promised.Fleets, 2)
}

// The stargates of the traveler are for 100 kT and 250 light-years. Their own fleets keep their cargo, and never lose a
// ship when the damage is under 100%.
func TestJumps(t *testing.T) {
	p := newParty(t, "thief")
	turn := p.turnOf(t, traveler)
	colony := planet(t, turn, barNone)
	orders := []game.Order{jump(peepingTom, colony), jump(defender, colony), jump(privateer, colony)}
	assert.Equal(t, game.GateFine, gateTo(t, turn, orders, peepingTom))
	assert.Equal(t, game.GateDanger, gateTo(t, turn, orders, defender))
	assert.Equal(t, game.GateDanger, gateTo(t, turn, orders, privateer))
	p.give(t, traveler, orders)
	p.play(t)

	after := p.turnOf(t, traveler)
	for number, damage := range map[int]int{peepingTom: 0, defender: 38, privateer: 50} {
		before, now := fleet(turn, number), fleet(after, number)
		require.NotNil(t, now)
		assert.Equal(t, colony.Point, now.Point, now.Name)
		assert.Empty(t, now.Route)
		require.Len(t, now.Composition, len(before.Composition))
		for i, s := range now.Composition {
			assert.Equal(t, before.Composition[i].Ships, s.Ships, now.Name)
			assert.Equal(t, damage, s.Damage/5, now.Name)
			assert.Equal(t, damage > 0, s.Damaged == 100, now.Name)
		}
	}
	assert.Equal(t, 100, fleet(after, privateer).Cargo.Ironium)
	assert.Equal(t, 500, fleet(after, privateer).Cargo.Colonists)
}

// The thief is a friend of the traveler, and can use their stargates. As a member of another race, it cannot take cargo.
func TestJumpWithTheStargatesOfAFriend(t *testing.T) {
	p := newParty(t, "thief")
	before := p.turnOf(t, traveler)
	home, colony := planet(t, before, perseus), planet(t, before, barNone)
	mine := planet(t, p.turn(t), redStorm)

	// Given by the traveler
	p.give(t, traveler, []game.Order{
		{Gift: &game.Gift{Planet: perseus, To: game.Target{Kind: game.TargetFleet, Owner: thief, Number: pickpockets}, Minerals: game.Minerals{Ironium: 30}}},
	})
	turn := p.play(t)
	require.Equal(t, 30, fleet(turn, pickpockets).Cargo.Ironium)

	const atHome = 0 // a fleet of the thief that has no stargate
	orders := []game.Order{jump(pickpockets, colony), jump(atHome, colony)}
	assert.Equal(t, game.GateUncertain, gateTo(t, turn, orders, pickpockets), "the player does not see the parts of the starbase")
	assert.Equal(t, game.GateNever, gateTo(t, turn, orders, atHome))
	p.give(t, traveler, nil)
	after := p.play(t, orders...)
	assert.Equal(t, colony.Point, fleet(after, pickpockets).Point)
	assert.Equal(t, 2, fleet(after, pickpockets).Ships)
	assert.Zero(t, fleet(after, pickpockets).Cargo.Ironium)
	assert.True(t, told(after, "has unloaded 30kT of minerals"), "it stays on %s", home.Name)
	assert.Equal(t, mine.Point, fleet(after, atHome).Point)
	assert.True(t, told(after, "stargate"))
}
