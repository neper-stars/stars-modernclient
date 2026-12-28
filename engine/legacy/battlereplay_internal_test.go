package legacy

import (
	"testing"

	"github.com/neper-stars/houston/blocks"
	"github.com/stretchr/testify/assert"

	"github.com/neper-stars/stars-modernclient/engine/game"
)

// What no recorded battle that we have shows: shields that come back, and an attack on several tokens.

func TestShieldsComeBack(t *testing.T) {
	f := fighter{ships: 2, shield: 95, fullShield: 100, regens: true}
	f.regen()
	assert.Equal(t, 100, f.shield, "not more than at first")
	f.take(blocks.KillRecord{ShieldDamage: 101})
	assert.Equal(t, 50, f.shield)
	f.regen()
	assert.Equal(t, 60, f.shield)
	f.take(blocks.KillRecord{ShieldDamage: 120})
	f.regen()
	assert.Zero(t, f.shield, "not once they are down")
}

func TestAttackOnSeveralTokens(t *testing.T) {
	fighters := []fighter{
		{ships: 1},
		{ships: 2, shield: 10, armor: 200, fullArmor: 100},
		{ships: 3, armor: 300, fullArmor: 100},
	}
	half := blocks.DV(250<<7 | 100) // all of them lost half of their armor
	got := attack(1, fighters, []blocks.KillRecord{
		{StackID: 1, WeaponFlags: strongBeamFlag, ShipsKilled: 2, ShieldDamage: 20},
		{StackID: 2, WeaponFlags: strongBeamFlag, ShipsKilled: 1, TargetDV: half},
	})
	assert.Equal(t, &game.Attack{Target: 1, Shields: 20, Armor: 200 + 200, Killed: 3, Shots: []game.Shot{
		{Token: 1, Weapon: game.StrongBeam, Hit: true, Kills: true},
		{Token: 2, Weapon: game.StrongBeam, Hit: true, Kills: true},
	}}, got)
}

// The torpedoes that miss only touch the shields, and are written before the other ones.
func TestSomeTorpedoesMiss(t *testing.T) {
	fighters := []fighter{{ships: 1}, {ships: 1, shield: 50, armor: 100, fullArmor: 100}}
	got := attack(1, fighters, []blocks.KillRecord{
		{StackID: 1, WeaponFlags: torpedoFlag | deflectedFlag | noHitFlag, ShieldDamage: 5},
		{StackID: 1, WeaponFlags: torpedoFlag, ShieldDamage: 20, TargetDV: blocks.DV(100<<7 | 100)},
	})
	assert.Equal(t, &game.Attack{Target: 1, Shields: 25, Armor: 20, Deflected: game.SomeDeflected, Shots: []game.Shot{
		{Token: 1, Weapon: game.Torpedo},
	}}, got)
}
