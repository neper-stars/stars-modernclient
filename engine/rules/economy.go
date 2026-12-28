package rules

import (
	"math"

	"github.com/neper-stars/stars-modernclient/engine/game"
)

// completeEconomy calculates what the colonists of a planet do.
func completeEconomy(p *game.Planet, race Race) {
	e, planet := p.Economy, planetOf(p)
	e.Resources = planet.resources(race)
	growth, _ := planet.growth(race)
	e.Growth = growth * hundred
	e.OperatingMines = planet.operatingMines(race)
	working := min(planet.Defenses, e.MaxDefenses)
	if race.AlternateReality {
		e.MaxMines, e.MaxFactories, e.MaxDefenses, e.MostMines, e.MostFactories = 0, 0, 0, 0, 0
		return
	}
	e.MostMines, e.MostFactories = planet.maxInstallations(race.MinesOperated), planet.maxInstallations(race.FactoriesOperated)
	e.MaxMines = race.operable(planet.Population, race.MinesOperated, e.MostMines)
	e.MaxFactories = race.operable(planet.Population, race.FactoriesOperated, e.MostFactories)
	e.MaxDefenses = min(planet.maxDefenses(), (planet.Population+24)/25)
	if now := min(planet.Defenses, e.MaxDefenses); working > 0 && now != working {
		// Each defense stops the same share of what the others let through
		e.Coverage = 1 - math.Pow(1-e.Coverage, float64(now)/float64(working))
	}
}

func (p Planet) operatingMines(race Race) int {
	if race.AlternateReality {
		return int(math.Sqrt(float64(p.Population)))
	}
	return min(p.Mines, race.operable(p.Population, race.MinesOperated, p.maxInstallations(race.MinesOperated)))
}

// robotOutput is what 10 robots mine, as 10 mines of an average race.
const robotOutput = 10

// mineAll calculates what will be mined on each planet until next year (EstMineralsMined in mine.c). It is nil where
// the player mines nothing.
func (w *world) mineAll(race Race) {
	robots := map[game.Point][]int{}
	for i := range w.Fleets {
		f := &w.Fleets[i]
		if f.Orders == nil || f.Orders.Here == nil || f.Orders.Here.Kind != game.TaskRemoteMine {
			continue
		}
		p, ok := w.planets[f.Point]
		// On its own planets, a fleet that has another destination does not count
		if ok && (p.Owner == nil || p.Economy != nil && race.AlternateReality && len(f.Route) == 0) {
			robots[f.Point] = append(robots[f.Point], w.robots(f))
		}
	}
	for i := range w.Planets {
		p := &w.Planets[i]
		p.Mined = nil
		orbiting := robots[p.Point]
		total := game.Minerals{}
		if p.Economy != nil {
			p.Economy.OrbitingMines = append([]int{}, orbiting...)
			if p.Population > 0 {
				output := race.MineOutput
				if race.AlternateReality {
					output = robotOutput
				}
				total = extract(p, planetOf(p).operatingMines(race), output)
			} else if len(orbiting) == 0 {
				continue
			}
		} else if p.Owner != nil || p.Concentration == nil || sum(orbiting) == 0 {
			continue
		}
		for _, mines := range orbiting {
			more := extract(p, mines, robotOutput)
			total.Ironium += more.Ironium
			total.Boranium += more.Boranium
			total.Germanium += more.Germanium
		}
		p.Mined = &total
	}
}

func sum(list []int) int {
	total := 0
	for _, n := range list {
		total += n
	}
	return total
}

func (w *world) robots(f *game.Fleet) int {
	total := 0
	for _, s := range f.Composition {
		if d, ok := w.designs[s.Design]; ok {
			total += s.Ships * d.Robots
		}
	}
	return min(total, maxFleetMining)
}

// extract gives what mines or robots find. The game keeps at least some minerals for those who live on a homeworld.
func extract(p *game.Planet, mines, output int) game.Minerals {
	if p.Concentration == nil {
		return game.Minerals{}
	}
	amount := func(concentration int) int {
		if p.Economy != nil && p.Homeworld {
			concentration = max(concentration, homeworldConcentration)
		}
		return mines * concentration * output / 10 / 100
	}
	return game.Minerals{
		Ironium: amount(p.Concentration.Ironium), Boranium: amount(p.Concentration.Boranium), Germanium: amount(p.Concentration.Germanium),
	}
}
