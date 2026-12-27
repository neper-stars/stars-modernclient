package rules

import "math"

// Ships are those of the same design in a fleet.
type Ships struct {
	Count int
	// Mass is the one of an empty ship, and Cargo what it can carry, in kT.
	Mass, Cargo int
	// Tanker is true for the ships that make fuel while they fly.
	Tanker bool
	// Engine is nil without any.
	Engine *Engine
}

// Engine is what propels a ship.
type Engine struct {
	// Count is how many of them there are, out of the Needed ones.
	Count, Needed int
	// Burns is the fuel for each warp, from 0 to 10, in percent of what the mass and the distance would need.
	Burns [MaxWarp + 1]int
	// Steady is true for the engines that are not slowed down to reach a warp that burns nothing.
	Steady bool
	// Safe is true for those that can fly at MaxWarp without danger.
	Safe bool
}

// MaxWarp is the fastest flight.
const MaxWarp = 10

// Fleet is what the calculations of fuel need to know of a fleet.
type Fleet struct {
	Ships []Ships
	// Cargo is in kT, with the colonists. Fuel is in mg.
	Cargo, Fuel int
	// Thrifty is true for a race with Improved Fuel Efficiency.
	Thrifty bool
}

// Leg is a flight between two waypoints.
type Leg struct {
	Distance float64
	// Warp is 0 when the fleet does not fly: it is stopped, or uses a stargate.
	Warp int
	// Refuels is true when the fleet gets fuel at the end.
	Refuels bool
}

const (
	// noEngine is what a ship burns when it lacks engines.
	noEngine = 99999
	// tankerFuel is what a tanker makes in a year.
	tankerFuel = 200
	// rangeTest is the distance used to calculate how far a fleet can go.
	rangeTest = 1000
	// economical is the most that an engine burns at the warp of IdealWarp.
	economical = 120
)

func (f Fleet) burns(s Ships, warp int) int {
	if s.Engine == nil || s.Engine.Count < s.Engine.Needed {
		return noEngine
	}
	burns := s.Engine.Burns[warp]
	if f.Thrifty {
		burns -= burns * 15 / 100
	}
	return burns
}

// burned is the fuel for this distance, in tenths of mg. The most efficient ships carry the cargo. (EstFuelUse in
// ship.c of the original.)
func (f Fleet) burned(warp, distance int) int {
	fuel, cargo := 0, f.Cargo
	for burns := 0; burns >= 0; burns = f.nextBurns(warp, burns) {
		for _, s := range f.Ships {
			if f.burns(s, warp) != burns {
				continue
			}
			carried := min(cargo, s.Count*s.Cargo)
			cargo -= carried
			fuel += (s.Count*s.Mass + carried) * burns * distance / 2000
		}
	}
	return fuel
}

// nextBurns is the next worse consumption in the fleet, -1 without any.
func (f Fleet) nextBurns(warp, after int) int {
	next := -1
	for _, s := range f.Ships {
		if burns := f.burns(s, warp); burns > after && (next < 0 || burns < next) {
			next = burns
		}
	}
	return next
}

func (f Fleet) fuel(warp, distance int) int {
	return (f.burned(warp, distance) + 9) / 10
}

// IdealWarp is the fastest one that is economical for all the ships. (IFindIdealWarp in ship.c.)
func (f Fleet) IdealWarp() int {
	warp := MaxWarp
	for _, s := range f.Ships {
		if s.Engine == nil {
			return 0
		}
		for warp > 0 && s.Engine.Burns[warp] > economical {
			warp--
		}
		if warp > 0 && s.Engine.Burns[warp] > 0 && !s.Engine.Steady {
			for slower := 1; slower <= 3 && warp >= 4+slower; slower++ {
				if s.Engine.Burns[warp-slower] == 0 {
					warp -= slower
					break
				}
			}
		}
		if warp == MaxWarp && !s.Engine.Safe {
			warp--
		}
	}
	return warp
}

// Range is how far the fleet can go at its ideal warp, in light-years. It is infinite when it burns nothing.
func (f Fleet) Range() (distance int, infinite bool) {
	per := f.burned(f.IdealWarp(), rangeTest) / 10
	switch {
	case per == 0:
		return 0, true
	case per > 100000: // as the original, less precise
		return f.Fuel / (per / 1000), false
	default:
		return f.Fuel * 1000 / per, false
	}
}

// FuelUse is the most fuel that the fleet needs to reach the end of each leg. (LFuelUseToWaypoint in ship.c.)
func (f Fleet) FuelUse(legs []Leg) []int {
	most, sinceRefuel := 0, 0
	uses := make([]int, len(legs))
	for i, leg := range legs {
		sinceRefuel += f.legFuel(leg)
		most = max(most, sinceRefuel)
		uses[i] = most
		if leg.Refuels {
			sinceRefuel = 0
		}
	}
	return uses
}

func (f Fleet) legFuel(leg Leg) int {
	if leg.Warp <= 0 || leg.Warp > MaxWarp {
		return 0
	}
	whole := f.fuel(leg.Warp, int(leg.Distance+0.9999))
	speed := leg.Warp * leg.Warp
	years := int((leg.Distance+0.99999)/float64(speed) + 0.9999)
	if years <= 1 {
		return whole
	}
	oneYear := f.fuel(leg.Warp, speed)
	rest := int(leg.Distance+0.99999) - speed*(years-1)
	whole = max(whole, oneYear*(years-1)+f.fuel(leg.Warp, rest))
	switch gain := f.gain(leg.Warp); {
	case gain <= 0:
		return whole
	case oneYear <= gain:
		return oneYear
	default:
		return min(whole, (oneYear-gain)*(years-1)+oneYear)
	}
}

// gain is the fuel that the fleet makes in a year of flight. (LCalcFuelGainFromRamScoops in util.c.)
func (f Fleet) gain(warp int) int {
	total := 0
	for _, s := range f.Ships {
		if s.Tanker {
			total += s.Count * tankerFuel
		}
		if s.Engine == nil {
			continue
		}
		// An engine that burns nothing makes fuel, and more when it would burn nothing faster
		for faster := 0; faster <= 3 && warp+faster <= MaxWarp && warp < MaxWarp && s.Engine.Burns[warp+faster] == 0; faster++ {
			total += s.Count * s.Engine.Count * (faster + 1) * warp * warp
		}
	}
	return total
}

// Distance is between two places, in light-years.
func Distance(dx, dy int) float64 {
	return math.Sqrt(float64(dx*dx + dy*dy))
}
