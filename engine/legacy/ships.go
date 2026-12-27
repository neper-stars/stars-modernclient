package legacy

import (
	"cmp"
	"slices"

	"github.com/neper-stars/houston/blocks"
	"github.com/neper-stars/houston/data"
	"github.com/neper-stars/houston/store"

	"github.com/neper-stars/stars-modernclient/engine/game"
)

// classes is imdCategory in the table of hulls of the original (data/parts/hulls.yaml of stars).
var classes = map[int]game.ShipClass{
	data.HullSmallFreighter:  game.Freighter,
	data.HullMediumFreighter: game.Freighter,
	data.HullLargeFreighter:  game.Freighter,
	data.HullSuperFreighter:  game.Freighter,
	data.HullScout:           game.Scout,
	data.HullFrigate:         game.Scout,
	data.HullDestroyer:       game.Scout,
	data.HullCruiser:         game.Warship,
	data.HullBattleCruiser:   game.Warship,
	data.HullBattleship:      game.Warship,
	data.HullDreadnought:     game.Warship,
	data.HullPrivateer:       game.Utility,
	data.HullRogue:           game.Utility,
	data.HullGalleon:         game.Utility,
	data.HullMiniColonyShip:  game.Colony,
	data.HullColonyShip:      game.Colony,
	data.HullMiniBomber:      game.Bomber,
	data.HullB17Bomber:       game.Bomber,
	data.HullStealthBomber:   game.Bomber,
	data.HullB52Bomber:       game.Bomber,
	data.HullMidgetMiner:     game.Miner,
	data.HullMiniMiner:       game.Miner,
	data.HullMiner:           game.Miner,
	data.HullMaxiMiner:       game.Miner,
	data.HullUltraMiner:      game.Miner,
	data.HullFuelTransport:   game.FuelTransport,
	data.HullSuperFuelXport:  game.FuelTransport,
	data.HullMiniMineLayer:   game.Utility,
	data.HullSuperMineLayer:  game.Utility,
	data.HullNubian:          game.Utility,
	data.HullMiniMorph:       game.Utility,
	data.HullMetaMorph:       game.Utility,
}

func (r reader) designs() []game.Design {
	list := []game.Design{}
	for _, d := range r.store.ShipDesignsByOwner(r.player.PlayerNumber) {
		list = append(list, game.Design{ID: d.DesignNumber, Name: d.Name})
	}
	slices.SortFunc(list, func(a, b game.Design) int { return cmp.Compare(a.ID, b.ID) })
	return list
}

func (r reader) composition(f *store.FleetEntity) []game.Squadron {
	list := []game.Squadron{}
	for number, ships := range f.ShipCounts {
		if ships == 0 {
			continue
		}
		squadron := game.Squadron{Design: number, Ships: ships}
		if d, ok := r.store.Design(f.Owner, number); ok {
			squadron.Name = d.Name
			if class, known := classes[d.HullId]; known {
				squadron.Class = &class
			}
		}
		list = append(list, squadron)
	}
	return list
}

func (r reader) primary(f *store.FleetEntity) int {
	slot, _ := blocks.PrimaryDesignSlot(f.ShipCounts, func(slot int) int {
		if d, ok := r.store.Design(f.Owner, slot); ok {
			return d.HullId
		}
		return -1
	})
	return slot
}

// busy follows CShipsScanVis in scan.c of the original: the other tasks are done at once.
func busy(f *store.FleetEntity) bool {
	if len(f.Waypoints) == 0 {
		return false
	}
	switch f.Waypoints[0].Task {
	case blocks.WaypointTaskRemoteMining, blocks.WaypointTaskScrapFleet, blocks.WaypointTaskLayMines, blocks.WaypointTaskPatrol:
		return true
	default:
		return false
	}
}
