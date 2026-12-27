package legacy

import (
	"github.com/neper-stars/houston/blocks"
	"github.com/neper-stars/houston/data"
	"github.com/neper-stars/houston/store"

	"github.com/neper-stars/stars-modernclient/engine/rules"
)

var (
	steadyEngines = map[int]bool{data.EngineTransGalacticMizerScoop: true, data.EngineGalaxyScoop: true}
	// safeEngines fly at warp 10 without danger.
	safeEngines = map[int]bool{
		data.EngineInterspace10: true, data.EngineEnigmaPulsar: true, data.EngineTransStar10: true,
		data.EngineTransGalacticMizerScoop: true, data.EngineGalaxyScoop: true,
	}
	tankers = map[int]bool{data.HullFuelTransport: true, data.HullSuperFuelXport: true}
)

// rulesFleet is a fleet of the player, for the calculations of fuel.
func (r reader) rulesFleet(f *store.FleetEntity) rules.Fleet {
	c := f.GetCargo()
	fleet := rules.Fleet{
		Cargo:   int(c.Ironium+c.Boranium+c.Germanium) + int(c.Population)/colonistsInFile,
		Fuel:    int(c.Fuel),
		Thrifty: r.player.HasLRT(blocks.LRTImprovedFuelEfficiency),
	}
	for number, count := range f.ShipCounts {
		if count == 0 {
			continue
		}
		d, ok := r.store.Design(f.Owner, number)
		if !ok {
			continue
		}
		ships := rules.Ships{Count: count, Mass: d.Mass(), Cargo: d.GetCargoCapacity(), Tanker: tankers[d.HullId]}
		if engine := d.GetEngine(); engine != nil {
			ships.Engine = &rules.Engine{Burns: engine.FuelPerMg, Steady: steadyEngines[engine.ID], Safe: safeEngines[engine.ID]}
			for _, item := range d.ItemsByCategory(blocks.ItemCategoryEngine) {
				ships.Engine.Count += item.Count
			}
			for _, slot := range d.Hull().Slots {
				if slot.Category == blocks.ItemCategoryEngine {
					ships.Engine.Needed += slot.MaxItems
				}
			}
		}
		fleet.Ships = append(fleet.Ships, ships)
	}
	return fleet
}

// legs are the flights to each waypoint after the first one, which is where the fleet is.
func (r reader) legs(f *store.FleetEntity) []rules.Leg {
	list := []rules.Leg{}
	for i, w := range f.Waypoints {
		if i == 0 {
			continue
		}
		previous := f.Waypoints[i-1]
		leg := rules.Leg{Distance: rules.Distance(w.X-previous.X, w.Y-previous.Y), Warp: w.Warp, Refuels: r.refuels(w)}
		if w.Warp == blocks.WarpStargate {
			leg.Warp = 0
		}
		list = append(list, leg)
	}
	return list
}

// refuels is true at a planet of the player whose starbase has a dock.
func (r reader) refuels(w *store.WaypointEntity) bool {
	if w.PositionObjectType != blocks.WaypointTargetPlanet {
		return false
	}
	p, ok := r.store.Planet(w.PositionObject)
	if !ok || !r.mine(p.Owner) || !p.HasStarbase {
		return false
	}
	d, ok := r.store.StarbaseDesign(p.Owner, p.StarbaseDesign)
	return ok && d.Hull() != nil && d.Hull().CargoCapacity > 0
}
