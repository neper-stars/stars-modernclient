package legacy

import (
	"github.com/neper-stars/stars-modernclient/engine/game"
)

// battlesReport gives the battles that the player recorded, counted as in the report of battles of the original (vcr.c).
func (r reader) battlesReport() []game.Battle {
	list := []game.Battle{}
	for _, b := range r.battles {
		battle := game.Battle{ID: b.BattleID, Point: game.Point{X: b.X, Y: b.Y}, Sides: b.PlayerCount}
		if b.PlanetID >= 0 {
			battle.Planet = &b.PlanetID
		}
		for _, stack := range b.Stacks {
			side := &battle.Theirs
			if r.mine(stack.OwnerPlayerID) {
				side = &battle.Ours
			}
			side.Units += stack.ShipCount
			if stack.DesignID >= firstStarbase {
				side.Starbase = true
				continue
			}
			class := game.Freighter // as the original without the design
			if d, ok := r.store.Design(stack.OwnerPlayerID, stack.DesignID); ok {
				class = classes[d.HullId]
			}
			battle.Classes = addSquadron(battle.Classes, class, stack.ShipCount)
		}
		for _, action := range b.Actions {
			for _, kill := range action.Kills {
				switch {
				case kill.StackID >= len(b.Stacks):
				case r.mine(b.Stacks[kill.StackID].OwnerPlayerID):
					battle.Ours.Dead += kill.ShipsKilled
				default:
					battle.Theirs.Dead += kill.ShipsKilled
				}
			}
		}
		battle.Tokens, battle.Phases = r.replay(b)
		list = append(list, battle)
	}
	return list
}

func addSquadron(list []game.ClassCount, class game.ShipClass, ships int) []game.ClassCount {
	for i := range list {
		if list[i].Class == class {
			list[i].Ships += ships
			return list
		}
	}
	return append(list, game.ClassCount{Class: class, Ships: ships})
}
