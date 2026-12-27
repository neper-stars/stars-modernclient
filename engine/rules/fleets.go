package rules

import (
	"fmt"
	"slices"

	"github.com/neper-stars/stars-modernclient/engine/game"
)

// world finds what a turn has by its numbers and places.
type world struct {
	*game.Turn
	designs map[int]*game.Design
	planets map[game.Point]*game.Planet
	// owned are the planets of the player, by ID, and fleets are their fleets, by number.
	owned  map[int]*game.Planet
	fleets map[int]*game.Fleet
}

func newWorld(turn *game.Turn) *world {
	w := &world{
		Turn: turn, designs: map[int]*game.Design{}, planets: map[game.Point]*game.Planet{},
		owned: map[int]*game.Planet{}, fleets: map[int]*game.Fleet{},
	}
	for i := range turn.Designs {
		w.designs[turn.Designs[i].ID] = &turn.Designs[i]
	}
	for i := range turn.Planets {
		p := &turn.Planets[i]
		w.planets[p.Point] = p
		if p.Economy != nil {
			w.owned[p.ID] = p
		}
	}
	for i := range turn.Fleets {
		if f := &turn.Fleets[i]; f.Orders != nil {
			w.fleets[f.Number] = f
		}
	}
	return w
}

const (
	// maxFleetMining is the most that the robots of a fleet can do.
	maxFleetMining = 4000
	// longestDesignName is how much of the name of a design is kept in the name of a mixed fleet.
	longestDesignName = 28
)

// complete calculates what a fleet of the player can do, from its ships, its cargo and its orders.
func (w *world) complete(f *game.Fleet) {
	o := f.Orders
	f.Ships, o.Mass, o.Mines, o.Sweeps, o.FuelCapacity, o.CargoCapacity = 0, 0, 0, 0, 0, 0
	cloak := 0
	for _, s := range f.Composition {
		f.Ships += s.Ships
		d, ok := w.designs[s.Design]
		if !ok {
			continue
		}
		o.Mass += s.Ships * d.Mass
		o.Mines += s.Ships * d.Mines
		o.Sweeps += s.Ships * d.Sweeps
		o.FuelCapacity += s.Ships * d.FuelCapacity
		o.CargoCapacity += s.Ships * d.CargoCapacity
		cloak += s.Ships * d.Mass * d.Cloak
	}
	empty := o.Mass
	o.Mass += weight(f.Cargo)
	o.Cloak = cloakOf(cloak, o.Mass)
	if w.Race.CargoHides {
		o.Cloak = cloakOf(cloak, empty)
	}
	f.Primary = w.primary(f)
	if !f.Named {
		f.Name = w.defaultName(f)
	}
	f.Busy = busy(o.Here)
	w.completeRoute(f)
}

// weight of what a fleet carries, in kT.
func weight(c *game.Cargo) int {
	if c == nil {
		return 0
	}
	return c.Ironium + c.Boranium + c.Germanium + c.Colonists/hundred
}

// cloakOf converts the units of a mass to percents. More units bring less and less.
func cloakOf(units, mass int) int {
	if units == 0 || mass == 0 {
		return 0
	}
	switch each := units / mass; {
	case each <= 100:
		return each / 2
	case each <= 300:
		return 50 + (each-100)/8
	case each <= 612:
		return 75 + (each-300)/24
	case each <= 1124:
		return 88 + (each-612)/64
	case each < 1380:
		return 96
	case each < 1612:
		return 97
	}
	return 98
}

// primary is the design with the most ships. Tankers only win against fewer ships.
func (w *world) primary(f *game.Fleet) int {
	best, most := -1, 0
	for _, s := range f.Composition {
		if s.Ships > most {
			best, most = s.Design, s.Ships
			if d, ok := w.designs[s.Design]; ok && d.Tanker {
				most--
			}
		}
	}
	return best
}

func (w *world) defaultName(f *game.Fleet) string {
	name := ""
	for _, s := range f.Composition {
		if s.Design == f.Primary {
			name = s.Name
		}
	}
	if name == "" {
		return fmt.Sprintf("Fleet #%d", f.Number+1)
	}
	if len(f.Composition) > 1 {
		if len(name) > longestDesignName {
			name = name[:longestDesignName]
		}
		name += "+"
	}
	return fmt.Sprintf("%s #%d", name, f.Number+1)
}

// busy is true for the tasks that keep a fleet where it is: the others are done at once.
func busy(task *game.Task) bool {
	if task == nil {
		return false
	}
	switch task.Kind {
	case game.TaskRemoteMine, game.TaskScrap, game.TaskLayMines, game.TaskPatrol:
		return true
	default:
		return false
	}
}

func (w *world) completeRoute(f *game.Fleet) {
	calculated := w.engines(f)
	f.Orders.Range = nil
	if distance, infinite := calculated.Range(); !infinite {
		f.Orders.Range = &distance
	}
	fuel := calculated.FuelUse(w.legs(f))
	from := f.Point
	for i := range f.Route {
		waypoint := &f.Route[i]
		waypoint.Fuel, waypoint.Years, waypoint.Gate = fuel[i], nil, game.GateFine
		if name, ok := w.name(waypoint.To); ok {
			waypoint.Name = name
		}
		switch {
		case waypoint.Stargate:
			if waypoint.Gate = w.gate(f, from, waypoint.Point); waypoint.Gate == game.GateFine {
				one := 1
				waypoint.Years = &one
			}
		case waypoint.Warp > 0:
			// The fraction of a light-year does not count (CchGetETA in util.c)
			years := max(1, yearsOf(int(Distance(waypoint.X-from.X, waypoint.Y-from.Y)), waypoint.Warp))
			waypoint.Years = &years
		}
		from = waypoint.Point
	}
}

func yearsOf(distance, warp int) int { return (distance + warp*warp - 1) / (warp * warp) }

// name of what is at a waypoint. Not ok when the player does not see it any more.
func (w *world) name(t game.Target) (name string, ok bool) {
	switch t.Kind {
	case game.TargetSpace, game.TargetMinefield:
		return "", true
	case game.TargetPacket:
		return "Mineral Packet", true
	case game.TargetSalvage:
		return "Salvage", true
	case game.TargetWormhole:
		return "Wormhole", true
	case game.TargetTrader:
		return "Mystery Trader", true
	case game.TargetPlanet:
		if i := slices.IndexFunc(w.Planets, func(p game.Planet) bool { return p.ID == t.Number }); i >= 0 {
			return w.Planets[i].Name, true
		}
	case game.TargetFleet:
		if i := slices.IndexFunc(w.Fleets, func(f game.Fleet) bool { return f.Owner == t.Owner && f.Number == t.Number }); i >= 0 {
			return w.Fleets[i].Name, true
		}
	}
	return "", false
}

// engines are a fleet of the player, for the calculations of fuel.
func (w *world) engines(f *game.Fleet) Fleet {
	fleet := Fleet{Cargo: weight(f.Cargo), Thrifty: w.Race.Thrifty}
	if f.Cargo != nil {
		fleet.Fuel = f.Cargo.Fuel
	}
	for _, s := range f.Composition {
		d, ok := w.designs[s.Design]
		if !ok {
			continue
		}
		ships := Ships{Count: s.Ships, Mass: d.Mass, Cargo: d.CargoCapacity, Tanker: d.Tanker}
		if e := d.Engine; e != nil {
			ships.Engine = &Engine{Count: e.Count, Needed: e.Needed, Steady: e.Steady, Safe: e.Safe}
			copy(ships.Engine.Burns[:], e.Burns)
		}
		fleet.Ships = append(fleet.Ships, ships)
	}
	return fleet
}

func (w *world) legs(f *game.Fleet) []Leg {
	list := make([]Leg, 0, len(f.Route))
	from := f.Point
	for _, to := range f.Route {
		leg := Leg{Distance: Distance(to.X-from.X, to.Y-from.Y), Warp: to.Warp}
		if to.Stargate {
			leg.Warp = 0
		}
		if to.To.Kind == game.TargetPlanet {
			leg.Refuels = docks(w.owned[to.To.Number])
		}
		list = append(list, leg)
		from = to.Point
	}
	return list
}

// docks is true for a planet of the player whose starbase has a dock: it gives fuel.
func docks(p *game.Planet) bool {
	if p == nil || p.Economy == nil || p.Economy.Starbase == nil {
		return false
	}
	dock := p.Economy.Starbase.Dock
	return dock == nil || *dock > 0
}

// gate tells whether a fleet can go through stargates between two places (FCanFleetUseStargates in util.c).
func (w *world) gate(f *game.Fleet, from, to game.Point) game.GateTrouble {
	source, destination := w.planets[from], w.planets[to]
	uncertain := false
	var in, out *game.Stargate
	switch {
	case destination == nil || w.empty(destination):
		return game.GateNever
	case destination.Economy == nil:
		uncertain = true
	default:
		if out = gateOf(destination); out == nil {
			return game.GateNever
		}
	}
	if in = gateOf(source); in == nil {
		switch {
		case w.jump(f):
			in = out
		case source == nil || source.Economy != nil || w.empty(source):
			return game.GateNever
		default:
			uncertain = true
		}
	}
	if uncertain {
		return game.GateUncertain
	}

	danger := false
	for _, s := range f.Composition {
		d, ok := w.designs[s.Design]
		if !ok {
			continue
		}
		damage, possible := gateDamage(in, out, int(Distance(to.X-from.X, to.Y-from.Y)), d.Mass)
		if !possible {
			return game.GateNever
		}
		danger = danger || damage > 0
	}
	switch {
	case danger:
		return game.GateDanger
	case weight(f.Cargo) > 0 && !w.Race.CargoJumps:
		return game.GateUnload
	default:
		return game.GateFine
	}
}

// empty is true when the player sees this year that a planet has no owner.
func (w *world) empty(p *game.Planet) bool {
	return p.Owner == nil && p.Reported != nil && *p.Reported == w.Year
}

func gateOf(p *game.Planet) *game.Stargate {
	if p == nil || p.Economy == nil || p.Economy.Starbase == nil {
		return nil
	}
	return p.Economy.Starbase.Gate
}

func (w *world) jump(f *game.Fleet) bool {
	return !slices.ContainsFunc(f.Composition, func(s game.Squadron) bool {
		d, ok := w.designs[s.Design]
		return !ok || !d.Jumps
	})
}

const (
	// anyRange is for the stargates without a limit of distance.
	anyRange = 8000
	// beyond is how many times the limits of a stargate can be exceeded.
	beyond = 5
	whole  = 10000
)

// gateDamage is in percent. (MdCalcStargateDamage in ship2.c.)
func gateDamage(in, out *game.Stargate, distance, mass int) (percent int, possible bool) {
	reach := anyRange
	if in.Range != nil {
		reach = *in.Range
	}
	survive, possible := whole, true
	exceed := func(value, limit int) {
		if value > limit {
			left := (limit*beyond - value) * (whole / (beyond - 1)) / limit
			possible = possible && left > 0
			survive = survive * left / whole
		}
	}
	exceed(distance, reach)
	for _, gate := range []*game.Stargate{in, out} {
		if gate.Mass != nil {
			exceed(mass, *gate.Mass)
		}
	}
	return (whole - survive) / 100, possible // the rounding can destroy all the ships of a jump that is possible
}

const (
	stargateWarp = 11
	// fastest is the warp of a fleet in a hurry: the next one can destroy ships.
	fastest = 9
)

// bestWarp is what the original chooses for a leg of a route, from 0 (IWarpForWaypoint in ship.c). It is stargateWarp
// for a stargate. The leg already has a warp, that counts for the use of fuel.
func (w *world) bestWarp(f *game.Fleet, leg int, hurry bool) int {
	calculated, waypoint := w.engines(f), &f.Route[leg]
	from := f.Point
	if leg > 0 {
		from = f.Route[leg-1].Point
	}
	distance := int(Distance(waypoint.X-from.X, waypoint.Y-from.Y))
	if w.gate(f, from, waypoint.Point) == game.GateFine {
		return stargateWarp
	}
	warp := w.warpWithFuel(f, calculated, leg, hurry || w.inHurry(f, waypoint.Task))
	if warp > 1 && waypoint.To.Kind != game.TargetFleet {
		for years := yearsOf(distance, warp); warp > 2 && yearsOf(distance, warp-1) == years; {
			warp--
		}
	}
	return warp
}

func (w *world) warpWithFuel(f *game.Fleet, calculated Fleet, leg int, hurry bool) int {
	ideal := calculated.IdealWarp()
	if ideal >= fastest {
		return min(ideal, MaxWarp)
	}
	waypoint, fuel, capacity := &f.Route[leg], calculated.Fuel, f.Orders.FuelCapacity
	legs := w.legs(f)
	planet := w.planets[waypoint.Point]
	known := planet != nil && (planet.Owner != nil || planet.Reported != nil)
	warp := fastest
	if !hurry && (!known || planet.Owner != nil && planet.Economy == nil) {
		// Maybe no fuel there
		warp = ideal
		if leg > 0 {
			if previous := f.Route[leg-1]; !previous.Stargate && previous.Warp > ideal {
				warp = previous.Warp
			}
		}
		if calculated.FuelUse(legs)[leg] >= capacity/10 || fuel < capacity*7/10 {
			return warp
		}
		warp++
	}
	for ; warp > ideal; warp-- {
		legs[leg].Warp = min(warp, MaxWarp)
		used := calculated.FuelUse(legs)[leg]
		if used <= fuel && (used <= fuel/2 || hurry || docks(planet)) {
			break
		}
	}
	return min(warp, MaxWarp)
}

// inHurry is true for the fleets that do not need their fuel after they arrive.
func (w *world) inHurry(f *game.Fleet, task *game.Task) bool {
	if task != nil && (task.Kind == game.TaskColonize || task.Kind == game.TaskScrap) {
		return true
	}
	return slices.ContainsFunc(f.Composition, func(s game.Squadron) bool {
		d, ok := w.designs[s.Design]
		return ok && d.Colonizes
	})
}
