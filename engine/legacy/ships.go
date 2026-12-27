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
		list = append(list, r.design(d))
	}
	slices.SortFunc(list, func(a, b game.Design) int { return cmp.Compare(a.ID, b.ID) })
	return list
}

// stealthUnits hide each kT of the ships of a Super Stealth race.
const stealthUnits = 300

func (r reader) design(d *store.DesignEntity) game.Design {
	normal, heavy, speed := d.GetMinelayingRate()
	design := game.Design{
		ID: d.DesignNumber, Name: d.Name, Mass: d.Mass(), FuelCapacity: d.GetFuelCapacity(), CargoCapacity: d.GetCargoCapacity(),
		Robots: d.GetMiningRate(), Mines: normal + heavy + speed, Sweeps: d.GetMinesweepRate(), Cloak: d.GetCloakPercent(),
		Colonizes: d.CanColonize() || d.CanBuildStarbase(), Tanker: tankers[d.HullId], Engine: engine(d),
	}
	if class, known := classes[d.HullId]; known {
		design.Class = &class
	}
	if r.player.PRT == blocks.PRTSuperStealth {
		design.Cloak += stealthUnits
	}
	for _, item := range d.ItemsByCategory(blocks.ItemCategoryMechanical) {
		design.Jumps = design.Jumps || item.ItemID == data.MechJumpGate
	}
	return design
}

func engine(d *store.DesignEntity) *game.Engine {
	model := d.GetEngine()
	if model == nil {
		return nil
	}
	e := &game.Engine{Burns: model.FuelPerMg[:], Steady: steadyEngines[model.ID], Safe: safeEngines[model.ID]}
	for _, item := range d.ItemsByCategory(blocks.ItemCategoryEngine) {
		e.Count += item.Count
	}
	for _, slot := range d.Hull().Slots {
		if slot.Category == blocks.ItemCategoryEngine {
			e.Needed += slot.MaxItems
		}
	}
	return e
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
