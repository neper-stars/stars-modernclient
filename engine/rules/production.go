// Package rules computes what the original client forecasts for the player. It knows nothing of files.
//
// It follows the original to the letter, roundings included: a forecast that differs from the game by one year is
// of no use to the player.
package rules

import "math"

// Minerals are Ironium, Boranium and Germanium, in kT.
type Minerals [3]int

// Cost is what one item needs.
type Cost struct {
	Minerals  Minerals
	Resources int
}

// list has the resources last, as the original.
func (c Cost) list() [4]int {
	return [4]int{c.Minerals[0], c.Minerals[1], c.Minerals[2], c.Resources}
}

// Kind of an item of a queue, when it changes the forecast.
type Kind int

// The kinds.
const (
	// Other is for ships, starbases, scanners...
	Other Kind = iota
	Mine
	Factory
	Defense
	Alchemy
	// MinTerraform is for what is only needed to make the planet habitable.
	MinTerraform
	Terraform
	Packet
)

// Item is a line of a production queue.
type Item struct {
	Kind Kind
	// Auto is for what is built each year, up to Count.
	Auto  bool
	Count int
	// Percent is how much of the first one is already paid.
	Percent int
	Cost    Cost
}

// Race is what the forecast needs to know of the owner.
type Race struct {
	// Growth is the most that the population can grow, in percent a year.
	Growth                           int
	ColonistsPerResource             int // in hundreds
	FactoryOutput, MineOutput        int // of 10
	FactoriesOperated, MinesOperated int // by 10,000 colonists
	AlternateReality                 bool
	EnergyTech                       int
	ResearchPercent                  int
	AlchemyCost                      int
}

// Planet is a planet of the player.
type Planet struct {
	// Population is in hundreds, and PopulationRest in hundredths of this.
	Population, PopulationRest int
	// MaxPopulation is in hundreds.
	MaxPopulation int
	// Value is for the race, negative when the planet is hostile.
	Value     int
	Homeworld bool

	Minerals       Minerals
	Concentrations Minerals
	// Fractions is what remains of the last percent of each concentration, in 1/256. 0 is for all of it.
	Fractions Minerals

	Mines, Factories, Defenses int
	// Terraformable is by how much the planet can still be improved.
	Terraformable int
	// SendsPackets is true with a mass driver and a destination.
	SendsPackets bool
	// ResearchGetsLeftovers is true when the planet keeps all its resources for its queue.
	ResearchGetsLeftovers bool
	// OrbitingMines are those of the fleets that mine the planet of an Alternate Reality race.
	OrbitingMines []int

	Queue []Item
}

const (
	// Unscheduled is for a year too far to be forecast.
	Unscheduled = 100
	// AsNeeded is for the alchemy that is only made to build what follows it.
	AsNeeded = -1
)

// Schedule is the years, from 1 for the next one, when the first and the last of an item will be built: Unscheduled
// when it is too far, both AsNeeded, or both 0 when it is skipped.
type Schedule struct{ First, Last int }

// Forecast returns when each item of the queue will be built, as EstimateItemProdSched of the original.
func (p Planet) Forecast(race Race) []Schedule {
	schedules, _ := p.forecast(race, false)
	return schedules
}

// ResearchSpending is what the planet gives to research next year: its part, and what its queue leaves.
// (ProjectedResearchSpending of the original, for one planet.)
func (p Planet) ResearchSpending(race Race) int {
	if len(p.Queue) == 0 {
		return p.resources(race)
	}
	_, spending := p.forecast(race, true)
	return spending
}

// forecast stops after a year when only the spending on research is wanted.
func (p Planet) forecast(race Race, oneYear bool) (schedules []Schedule, spending int) {
	schedules = make([]Schedule, len(p.Queue))
	done := make([]bool, len(p.Queue))
	p.Queue = append([]Item{}, p.Queue...)
	partial := Item{}
	left := len(p.Queue)
	finish := func(i int) {
		if !done[i] {
			done[i] = true
			left--
		}
	}
	for i, item := range p.Queue {
		if item.Count == 0 {
			// The original looks for the end of what does not exist: it never comes
			schedules[i] = Schedule{Unscheduled, Unscheduled}
			finish(i)
		}
	}

	for year := 1; year < Unscheduled && (left > 0 || oneYear); year++ {
		p.mine(race)
		stock := Cost{Minerals: p.Minerals, Resources: p.resources(race)}.list()
		research := 0
		if !p.ResearchGetsLeftovers {
			research = stock[3] * race.ResearchPercent / 100
			stock[3] -= research
		}
		alchemy := false
		for i := -1; i < len(p.Queue); i++ {
			item := &partial
			if i >= 0 {
				item = &p.Queue[i]
			}
			if item.Count == 0 {
				continue
			}
			if item.Kind == Alchemy && item.Auto {
				if i < len(p.Queue)-1 {
					schedules[i] = Schedule{AsNeeded, AsNeeded}
					finish(i)
					alchemy = true
					continue
				}
				item.Count = maxAlchemy
			}
			next := &partial
			if i < 0 {
				next = nil
			}
			built, result := p.build(race, item, next, &stock, alchemy)
			if i >= 0 && !done[i] {
				s := &schedules[i]
				if built > 0 && s.First == 0 {
					s.First = year
				}
				switch result {
				case skipped:
					if s.First != 0 {
						s.Last = year - 1
					}
					finish(i)
				case complete:
					s.Last = year
					finish(i)
				}
			}
			alchemy = false
			switch item.Kind {
			case Mine:
				p.Mines += built
			case Factory:
				p.Factories += built
			}
			if result == blocked {
				break
			}
		}
		if oneYear {
			return nil, research + stock[3]
		}
		copy(p.Minerals[:], stock[:3])
		change, rest := p.growth(race)
		p.Population, p.PopulationRest = p.Population+change, rest
	}
	for i := range schedules {
		if !done[i] {
			if schedules[i].First == 0 {
				schedules[i].First = Unscheduled
			}
			schedules[i].Last = Unscheduled
		}
	}
	return schedules, 0
}

const (
	// maxAlchemy is for the alchemy that uses all the resources.
	maxAlchemy = 1020
	maxAuto    = 1000
)

// outcome is what happens to an item during a year.
type outcome int

const (
	complete outcome = iota
	// skipped is for an automatic item with nothing to build.
	skipped
	// waiting is for an automatic item without minerals: what follows it can be built.
	waiting
	// blocked is for an item that uses the last resources.
	blocked
)

// limit is how many of an automatic item the planet can use.
func (p Planet) limit(race Race, kind Kind) int {
	change, _ := p.growth(race)
	next := p.Population + change
	switch kind {
	case Mine:
		return race.operable(next, race.MinesOperated, p.maxInstallations(race.MinesOperated)) - p.Mines
	case Factory:
		return race.operable(next, race.FactoriesOperated, p.maxInstallations(race.FactoriesOperated)) - p.Factories
	case Defense:
		if race.AlternateReality {
			return -p.Defenses
		}
		return min(p.maxDefenses(), (next+24)/25) - p.Defenses
	case MinTerraform:
		if p.Terraformable > 0 && change >= 0 && p.Value > 0 {
			return 0
		}
		return p.Terraformable
	case Terraform:
		return p.Terraformable
	case Packet:
		if !p.SendsPackets {
			return 0
		}
	}
	return maxAuto
}

// build is CBuildProdItem of the original. What is started goes to `next`, or stays in the item.
func (p Planet) build(race Race, item, next *Item, stock *[4]int, alchemize bool) (built int, result outcome) {
	work := *item
	if work.Auto {
		most := max(0, p.limit(race, work.Kind))
		if work.Count > most || work.Kind == Alchemy {
			work.Count = most
		}
	}
	cost := work.Cost.list()
	var paid [4]int
	for i := range cost {
		paid[i] = cost[i] * work.Percent / 100
	}
	noMinerals := false
	for work.Count > 0 {
		if affordable(cost, paid, *stock) {
			built++
			work.Count--
			work.Percent = 0
			for i := range cost {
				stock[i] -= cost[i] - paid[i]
				paid[i] = 0
			}
			continue
		}
		percent, missing, byMinerals, byResources := progress(cost, paid, *stock)
		if !byMinerals || !work.Auto {
			for i := range cost {
				add := cost[i]*percent/100 - paid[i]
				stock[i] -= add
				paid[i] += add
			}
			work.Percent = percent
			if !alchemize || byResources {
				break
			}
		} else if !alchemize {
			noMinerals = true
			break
		}
		made := max(0, min(stock[3]/race.AlchemyCost, missing))
		for i := range 3 {
			stock[i] += made
		}
		stock[3] -= made * race.AlchemyCost
		if made == missing {
			continue
		}
		if stock[3] > 0 && next != nil {
			rest := max(stock[3]*100/race.AlchemyCost, (stock[3]+1)*100/race.AlchemyCost-1)
			*next = Item{Kind: Alchemy, Count: 1, Percent: rest, Cost: Cost{Resources: race.AlchemyCost}}
			stock[3] -= rest * race.AlchemyCost / 100
		}
		break
	}
	if work.Kind == Alchemy {
		for i := range 3 {
			stock[i] += built
		}
	}
	switch {
	case noMinerals:
		result = waiting
	case work.Count == 0 && work.Auto && built == 0:
		result = skipped
	case work.Count == 0 && built > 0:
		result = complete
	default:
		result = blocked
	}
	if !work.Auto {
		*item = work
	} else if next != nil && next.Count == 0 && work.Percent > 0 {
		*next = work
		next.Count = 1
		next.Auto = false
	}
	return built, result
}

func affordable(cost, paid, stock [4]int) bool {
	for i := range cost {
		if cost[i]-paid[i] > stock[i] {
			return false
		}
	}
	return true
}

// progress is how far the next one can go, how much is missing of what limits it, and which limits were met.
func progress(cost, paid, stock [4]int) (percent, missing int, byMinerals, byResources bool) {
	percent = 100
	for i, c := range cost {
		if c == 0 || stock[i] >= c {
			continue
		}
		possible := max((stock[i]+paid[i])*100/c, (stock[i]+paid[i]+1)*100/c-1)
		if possible >= percent {
			continue
		}
		percent = possible
		missing = c - paid[i] - stock[i]
		if i == 3 {
			byResources = true
		} else {
			byMinerals = true
		}
	}
	return percent, missing, byMinerals, byResources
}

// maxInstallations is for a full planet.
func (p Planet) maxInstallations(operated int) int {
	return max(10, p.MaxPopulation*operated/100)
}

func (p Planet) maxDefenses() int {
	return min(max(p.Value*4, 10), 100)
}

func (r Race) operable(population, operated, most int) int {
	if r.AlternateReality {
		return 0
	}
	return max(1, min(most, population*operated/100))
}

// resources of a year, as CResourcesAtPlanet of the original.
func (p Planet) resources(race Race) int {
	if p.Population == 0 {
		return 0
	}
	population := p.Population
	if population > p.MaxPopulation {
		population = min((population-p.MaxPopulation)/2+p.MaxPopulation, 2*p.MaxPopulation)
	}
	if race.AlternateReality {
		energy := float64(population) * float64(max(1, race.EnergyTech)) / float64(race.ColonistsPerResource)
		return max(1, int(math.Sqrt(energy)*float64(max(25, p.Value))/10+0.999))
	}
	factories := min(p.Factories, race.operable(p.Population, race.FactoriesOperated, p.maxInstallations(race.FactoriesOperated)))
	return max(1, population/race.ColonistsPerResource+(factories*race.FactoryOutput+9)/10)
}

const (
	// A homeworld never gives less than this concentration.
	homeworldConcentration = 30
	// A percent of concentration lasts for this many kT, divided by the concentration.
	percentLasts = 12500
	wholePercent = 256
)

// mine adds the minerals of a year, as EstMineralsMined of the original.
func (p *Planet) mine(race Race) {
	if p.Population == 0 {
		return
	}
	mines, output := 0, race.MineOutput
	if race.AlternateReality {
		mines, output = int(math.Sqrt(float64(p.Population))), 10
	} else {
		mines = min(p.Mines, race.operable(p.Population, race.MinesOperated, p.maxInstallations(race.MinesOperated)))
	}
	p.dig(mines, output)
	if race.AlternateReality {
		for _, orbiting := range p.OrbitingMines {
			p.dig(orbiting, 10)
		}
	}
}

func (p *Planet) dig(mines, output int) {
	for i := range p.Minerals {
		concentration := p.Concentrations[i]
		if p.Homeworld {
			concentration = max(concentration, homeworldConcentration)
		}
		used := mines * concentration
		p.Minerals[i] += used * output / 10 / 100
		p.deplete(i, used/100)
	}
}

func (p *Planet) deplete(i, used int) {
	for used > 0 && p.Concentrations[i] > 1 {
		level, concentration := p.Fractions[i], p.Concentrations[i]
		if level == 0 {
			level = wholePercent
		}
		switch {
		case concentration > 100:
			concentration = 100
		case concentration < 5:
			concentration = 10
		case concentration < 25:
			concentration = 25
		}
		left := level * percentLasts / wholePercent / concentration
		if left <= used {
			used -= left
			p.Concentrations[i]--
			p.Fractions[i] = 0
			continue
		}
		left = min(max(1, (left-used)*wholePercent/(percentLasts/concentration)), level-1)
		p.Fractions[i] = left
		if left == 0 {
			p.Concentrations[i]--
		}
		return
	}
}

// growth of the population in a year, in hundreds, and the new PopulationRest, as ChgPopFromPlanet of the original.
func (p Planet) growth(race Race) (change, rest int) {
	if p.Population == 0 {
		return 0, p.PopulationRest
	}
	if p.Value < 0 {
		dead := max(1, p.Population*-p.Value/10)
		change, rest = dead/100, p.PopulationRest-dead%100
		if rest < 0 {
			change++
			rest += 100
		}
		return -change, rest
	}
	if p.MaxPopulation == 0 {
		return 0, p.PopulationRest // Alternate Reality without a starbase
	}
	rate := race.Growth * p.Value
	if p.Population > p.MaxPopulation/4 {
		full := p.Population * 1000 / p.MaxPopulation
		if p.Population >= p.MaxPopulation {
			if p.Population < p.MaxPopulation+10 {
				return 0, p.PopulationRest
			}
			rate = max(-300, 99-full/10) * 4
		} else {
			crowding := (1000 - full) * (1000 - full)
			if rate < 1000 {
				rate = rate * crowding / 562500
			} else {
				rate = rate / 10 * crowding / 562500 * 10
			}
		}
	}
	born := p.Population * (rate / 100)
	if born < 10_000_000 {
		born = p.Population * rate / 100
	}
	change, rest = born/100, born%100
	if change == 0 && rest == 0 {
		rest = 1
	}
	rest += p.PopulationRest
	if rest >= 100 {
		return change + 1, rest - 100
	}
	if rest < 0 {
		return change - 1, rest + 100
	}
	return change, rest
}
