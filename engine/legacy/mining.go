package legacy

import (
	"math"

	"github.com/neper-stars/houston/blocks"
	"github.com/neper-stars/houston/store"

	"github.com/neper-stars/stars-modernclient/engine/game"
)

const (
	// normalMining is the production of a race whose 10 mines give 10 kT, and that of robots.
	normalMining = 10
	// maxFleetMining is the most that the robots of a fleet can do.
	maxFleetMining = 4000
	// homeworldConcentration is the least that the mines of a homeworld find.
	homeworldConcentration = 30
	// colonistsInFile is how many people the files, and the formulas of the original, count as one.
	colonistsInFile = 100
)

// mined is what will be mined on a planet until next year, as EstMineralsMined in mine.c of the original. Nil
// when the player mines nothing there.
func (r reader) mined(p *store.PlanetEntity) *game.Minerals {
	energy := r.player.PRT == blocks.PRTAlternateReality // this race mines without mines
	total := game.Minerals{}
	switch {
	case r.mine(p.Owner) && p.Population > 0:
		production := r.player.Production.MineProduction
		if energy {
			production = normalMining
		}
		total = extract(p, r.operatingMines(p), production, true)
	case p.Owner < 0 && p.CanSeeEnvironment():
	default:
		return nil
	}
	robots := 0
	if p.Owner < 0 || energy {
		for _, f := range r.store.FleetsByOwner(r.player.PlayerNumber) {
			// On its own planets, a fleet that has another destination does not count
			if f.X != p.X || f.Y != p.Y || !remoteMining(f) || (p.Owner >= 0 && len(f.Waypoints) > 1) {
				continue
			}
			amount := r.robots(f)
			robots += amount
			more := extract(p, amount, normalMining, energy && p.Owner >= 0)
			total.Ironium += more.Ironium
			total.Boranium += more.Boranium
			total.Germanium += more.Germanium
		}
	}
	if p.Owner < 0 && robots == 0 {
		return nil
	}
	return &total
}

// extract gives what mines or robots find. The game keeps at least some minerals for the mines of a homeworld.
func extract(p *store.PlanetEntity, mines, production int, inhabited bool) game.Minerals {
	amount := func(concentration int) int {
		if inhabited && p.IsHomeworld {
			concentration = max(concentration, homeworldConcentration)
		}
		return mines * concentration * production / normalMining / 100
	}
	return game.Minerals{Ironium: amount(p.IroniumConc), Boranium: amount(p.BoraniumConc), Germanium: amount(p.GermaniumConc)}
}

// operatingMines is limited by the colonists and by what the planet can support. The colonists of an Alternate Reality
// race mine without mines.
func (r reader) operatingMines(p *store.PlanetEntity) int {
	if r.player.PRT == blocks.PRTAlternateReality {
		return int(math.Sqrt(float64(p.Population / colonistsInFile)))
	}
	return min(p.Mines, r.maxOperableMines(p))
}

// maxOperableMines is CMaxOperableMines in produce.c of the original.
func (r reader) maxOperableMines(p *store.PlanetEntity) int {
	if r.player.PRT == blocks.PRTAlternateReality {
		return 0
	}
	workers := int(p.Population) / colonistsInFile * r.player.Production.MinesOperate / 100
	return max(1, min(p.MaxMines(r.store, r.player), workers))
}

func remoteMining(f *store.FleetEntity) bool {
	return len(f.Waypoints) > 0 && f.Waypoints[0].Task == blocks.WaypointTaskRemoteMining
}

func (r reader) robots(f *store.FleetEntity) int {
	total := 0
	for number, ships := range f.ShipCounts {
		if d, ok := r.store.Design(f.Owner, number); ok && ships > 0 {
			total += d.GetMiningRate() * ships
		}
	}
	return min(total, maxFleetMining)
}
