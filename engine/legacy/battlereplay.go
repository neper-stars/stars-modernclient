package legacy

import (
	"slices"

	"github.com/neper-stars/houston/blocks"
	"github.com/neper-stars/houston/store"

	"github.com/neper-stars/stars-modernclient/engine/game"
)

// The weapon of a KillRecord (GrfWeapon in enums.h).
const (
	strongBeamFlag = 0x02
	torpedoFlag    = 0x04
	noHitFlag      = 0x40
	deflectedFlag  = 0x80
)

const (
	noInitiative = 255 // of an unarmed ship
	// tellsDisengage is how many squares are left when the original begins to say that a token disengages, whatever its
	// plan says (SetVCRBoard in vcr.c).
	tellsDisengage = 4
)

// fighter is a token during the battle, as the original keeps it (TOK).
type fighter struct {
	ships  int
	shield int // of each ship
	armor  int // of all of them
	damage blocks.DV

	fullShield int
	fullArmor  int // of each ship
	regens     bool
	tactic     game.Tactic
	shown      game.TokenState
}

// replay gives what the Battle VCR of the original shows, phase after phase (vcr.c).
func (r reader) replay(b blocks.BattleBlock) ([]game.Token, []game.BattlePhase) {
	tokens, fighters := make([]game.Token, len(b.Stacks)), make([]fighter, len(b.Stacks))
	for i, stack := range b.Stacks {
		tokens[i], fighters[i] = r.token(stack)
	}

	phases := []game.BattlePhase{}
	round := 0
	for i, p := range b.Phases() {
		if p.StackID >= len(fighters) || p.TargetID >= len(fighters) {
			break // not a battle that we can read
		}
		if p.Round > round {
			round = p.Round
			for f := range fighters {
				fighters[f].regen()
			}
		}
		actor := &fighters[p.StackID]
		if p.SquaresToLeave == tellsDisengage {
			actor.tactic = game.Disengage
		}
		phase := game.BattlePhase{
			Round: p.Round + 1, Token: p.StackID, Tactic: actor.tactic, ToLeave: p.SquaresToLeave, Changes: []game.TokenChange{},
		}
		if !p.Left {
			phase.Square = &game.Square{X: p.GridX, Y: p.GridY}
		}
		kills := slices.DeleteFunc(slices.Clone(b.Actions[i].Kills), func(k blocks.KillRecord) bool { return k.StackID >= len(fighters) })
		if len(kills) > 0 {
			phase.Attack = attack(p.TargetID, fighters, kills)
		}
		for number := range fighters {
			now := fighters[number].after(killsOf(number, kills))
			if now != fighters[number].shown {
				phase.Changes = append(phase.Changes, game.TokenChange{Token: number, TokenState: now})
				fighters[number].shown = now
			}
		}
		for _, kill := range kills {
			fighters[kill.StackID].take(kill)
		}
		phases = append(phases, phase)
	}
	return tokens, phases
}

func (r reader) token(stack blocks.BattleStack) (game.Token, fighter) {
	x, y := stack.Grid()
	token := game.Token{
		Owner: stack.OwnerPlayerID, Design: stack.DesignID, Starbase: stack.IsStarbase,
		Square: game.Square{X: x, Y: y}, Moves: stack.Movement, Jamming: stack.JammerPercent,
		Primary: preys[stack.PrimaryTarget], Secondary: preys[stack.SecondaryTarget], Tactic: tactics[stack.Tactic], ToLeave: stack.SquaresToLeave,
	}
	d, found := r.store.Design(stack.OwnerPlayerID, stack.DesignID)
	if token.Starbase {
		token.Design -= firstStarbase
		d, found = r.store.StarbaseDesign(stack.OwnerPlayerID, token.Design)
	}
	if stack.InitiativeMin < noInitiative {
		token.Initiative = stack.InitiativeMin
	}
	f := fighter{
		ships: stack.ShipCount, shield: stack.ShieldHP, damage: stack.DamageState,
		fullShield: stack.ShieldHP, regens: stack.RegensShields, tactic: token.Tactic,
	}
	if found {
		token.Name = d.Name
		if hull := d.Hull(); hull != nil {
			token.Hull = hull.Name
		}
		if class, known := classes[d.HullId]; known && !token.Starbase {
			token.Class = &class
		}
		for _, b := range d.RawBlocks() {
			if block, ok := b.(blocks.DesignBlock); ok && block.IsFullDesign {
				f.fullArmor = block.Armor
			}
		}
	}
	f.armor = store.ArmorRemainingHP(f.damage, f.fullArmor, f.ships)
	f.shown = f.after(nil)
	token.State = f.shown
	return token, f
}

func killsOf(number int, kills []blocks.KillRecord) []blocks.KillRecord {
	return slices.DeleteFunc(slices.Clone(kills), func(k blocks.KillRecord) bool { return k.StackID != number })
}

// after is what the original shows during the phase where the token receives these (GetVCRStats).
func (f fighter) after(kills []blocks.KillRecord) game.TokenState {
	now := game.TokenState{Ships: f.ships, Armor: f.armor}
	damage, shields := f.damage, 0
	for _, kill := range kills {
		now.Ships -= kill.ShipsKilled
		shields += kill.ShieldDamage
		damage = kill.TargetDV
	}
	if now.Ships < 1 {
		return game.TokenState{}
	}
	if len(kills) > 0 {
		now.Armor = store.ArmorRemainingHP(damage, f.fullArmor, now.Ships)
	}
	now.Shields = max(f.shield*now.Ships-shields, 0)
	if !damage.IsZero() {
		now.Damaged = max(now.Ships*damage.PctSh()/100, 1)
		now.Damage = max(damage.PctDp()/5, 1)
	}
	return now
}

// take is what the original does before the next phase (SetVCRBoard).
func (f *fighter) take(kill blocks.KillRecord) {
	f.ships -= kill.ShipsKilled
	f.damage = kill.TargetDV
	f.armor = store.ArmorRemainingHP(f.damage, f.fullArmor, max(f.ships, 0))
	if kill.ShieldDamage == 0 {
		return
	}
	if f.shield*f.ships > kill.ShieldDamage {
		f.shield -= kill.ShieldDamage / f.ships
	} else {
		f.shield = 0
	}
}

// regen gives back a tenth of the shields that are still up, each round (RegenShield in battle.c).
func (f *fighter) regen() {
	if f.regens && f.shield > 0 {
		f.shield = min(f.shield+f.fullShield/10, f.fullShield)
	}
}

// attack is what the original tells of it, and draws (DrawVCR and AnimateAttack).
func attack(target int, fighters []fighter, kills []blocks.KillRecord) *game.Attack {
	result := &game.Attack{Target: target, Shots: []game.Shot{}}
	flags := 0
	for number, f := range fighters {
		received := killsOf(number, kills)
		if len(received) == 0 {
			continue
		}
		now := f.after(received)
		result.Armor += f.armor - now.Armor
		if now.Ships == 0 {
			result.Shields += f.shield * f.ships
		}
		for _, kill := range received {
			result.Killed += kill.ShipsKilled
			if now.Ships > 0 {
				result.Shields += kill.ShieldDamage
			}
			if number == target && kill.WeaponFlags&(noHitFlag|deflectedFlag) != 0 {
				flags = kill.WeaponFlags
			}
		}
	}
	switch {
	case flags&noHitFlag != 0 && result.Armor == 0:
		result.Deflected = game.AllDeflected
	case flags != 0:
		result.Deflected = game.SomeDeflected
	}
	for _, kill := range kills {
		if count := len(result.Shots); count == 0 || result.Shots[count-1].Token != kill.StackID {
			result.Shots = append(result.Shots, game.Shot{Token: kill.StackID, Weapon: game.Beam, Hit: true})
		}
		shot := &result.Shots[len(result.Shots)-1]
		switch {
		case kill.WeaponFlags&torpedoFlag != 0:
			shot.Weapon = game.Torpedo
		case kill.WeaponFlags&strongBeamFlag != 0:
			shot.Weapon = game.StrongBeam
		}
		shot.Hit = shot.Hit && kill.WeaponFlags&noHitFlag == 0
		shot.Kills = shot.Kills || kill.ShipsKilled > 0
	}
	return result
}
