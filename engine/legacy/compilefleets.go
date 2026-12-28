package legacy

import (
	"errors"
	"fmt"
	"slices"

	"github.com/neper-stars/houston/blocks"
	"github.com/neper-stars/houston/orders"
	"github.com/neper-stars/houston/store"

	"github.com/neper-stars/stars-modernclient/engine/game"
)

// squad is what the orders change of a fleet, in the state after the previous orders.
type squad struct {
	place  orders.Target
	ships  map[int]int // by design
	here   orders.Task
	legs   []step
	repeat bool
}

// step is a waypoint as the order files have it. It can be compared.
type step struct {
	to   orders.Target
	warp int
	task orders.Task
}

const maxFleets = 512

func (c *compiler) addFleets() {
	fleets := c.store.FleetsByOwner(c.player.PlayerNumber)
	for _, f := range fleets {
		s := &squad{place: orders.AtPoint(f.X, f.Y), ships: map[int]int{}, repeat: f.RepeatOrders}
		if len(f.Waypoints) > 0 {
			s.place = position(f.Waypoints[0])
			s.here, _ = c.task(task(f.Waypoints[0]))
			for _, w := range f.Waypoints[1:] {
				c.places[c.targetOf(w)] = position(w)
			}
		}
		for _, d := range f.GetDesigns(c.store) {
			s.ships[d.Design.DesignNumber] += d.Count
		}
		c.fleets[f.FleetNumber] = s
	}
	// The routes can go to other fleets, that are all there now
	for _, f := range fleets {
		s := c.fleets[f.FleetNumber]
		for i, w := range f.Waypoints {
			if i == 0 {
				continue
			}
			leg, err := c.step(c.leg(w))
			if err != nil {
				leg = step{} // what cannot be written again differs from any order
			}
			s.legs = append(s.legs, leg)
		}
	}
}

func (c *compiler) fleet(number int) (*squad, error) {
	if s, ok := c.fleets[number]; ok {
		return s, nil
	}
	return nil, fmt.Errorf("fleet %d is not one of the player", number)
}

// position is the target of a waypoint, as the files have it.
func position(w *store.WaypointEntity) orders.Target {
	switch w.PositionObjectType {
	case blocks.WaypointTargetPlanet:
		return orders.AtPlanet(w.PositionObject, w.X, w.Y)
	case blocks.WaypointTargetFleet:
		return orders.AtFleet(w.PositionObject>>fleetNumberBits, w.PositionObject&(1<<fleetNumberBits-1), w.X, w.Y)
	case blocks.WaypointTargetWormhole:
		return orders.AtObject(w.PositionObject, w.X, w.Y)
	default:
		return orders.AtPoint(w.X, w.Y)
	}
}

func (c *compiler) route(r *game.Route) error {
	fleet, err := c.fleet(r.Fleet)
	if err != nil {
		return err
	}
	here, err := c.task(r.Here)
	if err != nil {
		return err
	}
	legs := make([]step, 0, len(r.Legs))
	for i, leg := range r.Legs {
		s, err := c.step(leg)
		if err != nil {
			return fmt.Errorf("waypoint %d: %w", i+1, err)
		}
		legs = append(legs, s)
	}

	// Only what changes is written, like the original client does
	if here != fleet.here {
		err = c.file.ChangeWaypoint(r.Fleet, 0, fleet.place, 0, here)
	}
	for i := len(fleet.legs); i > len(legs); i-- {
		err = errors.Join(err, c.file.DeleteWaypoint(r.Fleet, i))
	}
	for i, s := range legs {
		switch {
		case i >= len(fleet.legs):
			err = errors.Join(err, c.file.AddWaypoint(r.Fleet, i+1, s.to, s.warp, s.task))
		case s != fleet.legs[i]:
			err = errors.Join(err, c.file.ChangeWaypoint(r.Fleet, i+1, s.to, s.warp, s.task))
		}
	}
	if r.Repeat != fleet.repeat {
		err = errors.Join(err, c.file.RepeatOrders(r.Fleet, r.Repeat))
	}
	fleet.here, fleet.legs, fleet.repeat = here, legs, r.Repeat
	return err
}

const maxWarp = 10

func (c *compiler) step(leg game.Leg) (step, error) {
	to, err := c.target(leg.To)
	if err != nil {
		return step{}, err
	}
	task, err := c.task(leg.Task)
	if err != nil {
		return step{}, err
	}
	warp := leg.Warp
	switch {
	case leg.Stargate && warp != 0:
		return step{}, fmt.Errorf("warp %d through a stargate", warp)
	case leg.Stargate:
		warp = blocks.WarpStargate
	case warp < 0 || warp > maxWarp:
		return step{}, fmt.Errorf("warp %d", warp)
	}
	return step{to: to, warp: warp, task: task}, nil
}

// objectKinds are the kinds of objects, as the numbers of the files have them.
var objectKinds = map[game.TargetKind]int{
	game.TargetMinefield: blocks.ObjectTypeMinefield,
	game.TargetPacket:    blocks.ObjectTypePacketSalvage,
	game.TargetSalvage:   blocks.ObjectTypePacketSalvage,
	game.TargetWormhole:  blocks.ObjectTypeWormhole,
	game.TargetTrader:    blocks.ObjectTypeMysteryTrader,
}

// bounds of the coordinates: the map starts at 1000 and has as much space after it.
func (c *compiler) bounds() (low, high int) {
	const smallest, border = 400, 1000
	return 0, 2*border + smallest*(int(c.store.UniverseSize)+1)
}

// target finds something that the player sees.
func (c *compiler) target(t game.Target) (orders.Target, error) {
	if t.Kind == game.TargetFleet && c.mine(t.Owner) { // may be new, or have been merged
		s, err := c.fleet(t.Number)
		if err != nil {
			return orders.Target{}, err
		}
		return orders.AtFleet(t.Owner, t.Number, s.place.X, s.place.Y), nil
	}
	if place, ok := c.places[t]; ok {
		return place, nil
	}
	missing := fmt.Errorf("no %q with the number %d of player %d", t.Kind, t.Number, t.Owner)
	switch t.Kind {
	case game.TargetSpace:
		if low, high := c.bounds(); min(t.X, t.Y) < low || max(t.X, t.Y) > high {
			return orders.Target{}, fmt.Errorf("%d, %d is outside of the map", t.X, t.Y)
		}
		return orders.AtPoint(t.X, t.Y), nil
	case game.TargetPlanet:
		if p, ok := c.store.Planet(t.Number); ok {
			return orders.AtPlanet(t.Number, p.X, p.Y), nil
		}
		return orders.Target{}, missing
	case game.TargetFleet:
		if f, ok := c.store.Fleet(t.Owner, t.Number); ok {
			return orders.AtFleet(t.Owner, t.Number, f.X, f.Y), nil
		}
		return orders.Target{}, missing
	}
	if kind, ok := objectKinds[t.Kind]; ok {
		if o, ok := c.store.Object(kind, t.Owner, t.Number); ok && objectKind(o) == t.Kind {
			return orders.AtObject(kind<<(fleetNumberBits+ownerBits)|t.Owner<<fleetNumberBits|t.Number, o.X, o.Y), nil
		}
	}
	return orders.Target{}, missing
}

func (c *compiler) task(t *game.Task) (orders.Task, error) {
	if t == nil {
		return orders.NoTask, nil
	}
	switch t.Kind {
	case game.TaskTransport:
		return c.transport(t.Transports)
	case game.TaskColonize:
		return orders.Colonize, nil
	case game.TaskRemoteMine:
		return orders.RemoteMine, nil
	case game.TaskMerge:
		return orders.MergeFleet, nil
	case game.TaskScrap:
		return orders.ScrapFleet, nil
	case game.TaskRoute:
		return orders.Route, nil
	case game.TaskLayMines:
		if t.Years == nil {
			return orders.LayMines(orders.Forever), nil
		}
		if *t.Years < 1 || *t.Years > layMinesForever {
			return orders.NoTask, fmt.Errorf("%d years of mine laying", *t.Years)
		}
		return orders.LayMines(*t.Years), nil
	case game.TaskPatrol:
		warp := 0
		if t.Warp != nil {
			warp = *t.Warp
		}
		if t.Range == nil {
			return orders.PatrolAt(blocks.PatrolRangeAnyEnemy, warp), nil
		}
		for i := range blocks.PatrolRangeAnyEnemy {
			if blocks.PatrolRangeLY(i) == *t.Range {
				return orders.PatrolAt(i, warp), nil
			}
		}
		return orders.NoTask, fmt.Errorf("patrol within %d light-years", *t.Range)
	case game.TaskTransfer:
		if t.Player == nil {
			return orders.NoTask, errors.New("nobody to transfer the fleet to")
		}
		if *t.Player < 0 || *t.Player >= int(c.store.PlayerCount) || c.mine(*t.Player) {
			return orders.NoTask, fmt.Errorf("the fleet cannot be transferred to player %d", *t.Player)
		}
		return orders.TransferFleet(*t.Player), nil
	default:
		return orders.NoTask, fmt.Errorf("unknown task %q", t.Kind)
	}
}

const maxPercent = 100

func (c *compiler) transport(list []game.Transport) (orders.Task, error) {
	var cargo [blocks.TransportCargoTypeCount]blocks.TransportOrder
	for _, t := range list {
		kind := slices.Index(cargoNames[:], t.Cargo)
		if kind < 0 || cargo[kind].Action != 0 {
			return orders.NoTask, fmt.Errorf("unknown or repeated cargo %q", t.Cargo)
		}
		for number, action := range transportActions {
			if action == t.Action {
				cargo[kind] = blocks.TransportOrder{Action: number, Value: t.Amount}
			}
		}
		if cargo[kind].Action == 0 {
			return orders.NoTask, fmt.Errorf("unknown action %q", t.Action)
		}
		if percent := t.Action == game.FillTo || t.Action == game.WaitFor; percent && t.Amount > maxPercent {
			return orders.NoTask, fmt.Errorf("%d%% of %s", t.Amount, t.Cargo)
		}
	}
	return orders.Transport(cargo), nil
}

// gift is one kind of cargo that the player gave to somebody.
type gift struct {
	to    game.Target
	cargo int
}

// peoplePerKT is how many colonists weigh 1 kT.
const peoplePerKT = 100

func (c *compiler) transfer(t *game.CargoTransfer) error {
	fleet, err := c.fleet(t.Fleet)
	if err != nil {
		return err
	}
	switch t.With.Kind {
	case game.TargetPlanet, game.TargetFleet, game.TargetPacket, game.TargetSalvage, game.TargetSpace:
	default:
		return fmt.Errorf("transfer of cargo with %q", t.With.Kind)
	}
	with, err := c.target(t.With)
	if err != nil {
		return err
	}
	if with.X != fleet.place.X || with.Y != fleet.place.Y {
		return errors.New("transfer of cargo with something far away")
	}
	if t.With.Kind == game.TargetFleet && c.mine(t.With.Owner) && t.With.Number == t.Fleet {
		return errors.New("transfer of cargo of a fleet with itself")
	}
	if t.Load.Colonists%peoplePerKT != 0 {
		return fmt.Errorf("%d colonists, not a multiple of %d", t.Load.Colonists, peoplePerKT)
	}
	cargo := orders.Cargo{
		Ironium: t.Load.Ironium, Boranium: t.Load.Boranium, Germanium: t.Load.Germanium,
		Colonists: t.Load.Colonists / peoplePerKT, Fuel: t.Load.Fuel,
	}
	switch t.With.Kind {
	case game.TargetSpace:
		if err := c.takeBackOnly(t.With.Point, cargo); err != nil {
			return err
		}
		thrown := orders.Cargo{
			Ironium: -cargo.Ironium, Boranium: -cargo.Boranium, Germanium: -cargo.Germanium, Colonists: -cargo.Colonists, Fuel: -cargo.Fuel,
		}
		return c.file.Jettison(t.Fleet, thrown)
	case game.TargetPlanet, game.TargetFleet:
		if err := c.takeOnlyWhatIsAllowed(t.With, cargo); err != nil {
			return err
		}
	default: // the host gives no more than there is, to anybody
	}
	return c.file.TransferCargo(t.Fleet, with, cargo)
}

func (c *compiler) gift(g *game.Gift) error {
	p, ok := c.store.Planet(g.Planet)
	if !ok || !c.mine(p.Owner) {
		return fmt.Errorf("planet %d is not one of the player", g.Planet)
	}
	if g.To.Kind != game.TargetFleet || c.mine(g.To.Owner) {
		return errors.New("gift to something else than a fleet of another player")
	}
	to, err := c.target(g.To)
	if err != nil {
		return err
	}
	if to.X != p.X || to.Y != p.Y {
		return errors.New("gift to a fleet far away")
	}
	return c.file.GiveMinerals(g.Planet, to, g.Minerals.Ironium, g.Minerals.Boranium, g.Minerals.Germanium)
}

// takeOnlyWhatIsAllowed refuses to load what belongs to somebody else: the host would do it. The player can take back
// what they just gave, and the minerals that the scanners of a thief show them this year.
func (c *compiler) takeOnlyWhatIsAllowed(with game.Target, cargo orders.Cargo) error {
	owner := with.Owner
	if with.Kind == game.TargetPlanet {
		p, _ := c.store.Planet(with.Number)
		if owner = p.Owner; owner < 0 {
			return nil // nobody
		}
		with = game.Target{Kind: with.Kind, Number: with.Number} // the only fields that tell planets apart
	} else {
		with = game.Target{Kind: with.Kind, Owner: with.Owner, Number: with.Number}
	}
	if c.mine(owner) {
		return nil
	}
	seen := c.minerals(with)
	for i, amount := range []int{cargo.Ironium, cargo.Boranium, cargo.Germanium, cargo.Colonists, cargo.Fuel} {
		if i == blocks.CargoColonists && with.Kind == game.TargetFleet && amount < 0 {
			return errors.New("colonists given to the fleet of another player")
		}
		key := gift{to: with, cargo: i}
		c.given[key] -= amount
		if amount > 0 && c.given[key]+seen[i] < 0 {
			return fmt.Errorf("the %s belongs to another player", cargoNames[i])
		}
	}
	return nil
}

// takeBackOnly refuses to take from space more than what the player threw there: the host would create it.
func (c *compiler) takeBackOnly(place game.Point, cargo orders.Cargo) error {
	for i, amount := range []int{cargo.Ironium, cargo.Boranium, cargo.Germanium, cargo.Colonists, cargo.Fuel} {
		key := gift{to: game.Target{Kind: game.TargetSpace, Point: place}, cargo: i}
		c.given[key] -= amount
		if amount > 0 && (i == blocks.CargoFuel || c.given[key] < 0) {
			return fmt.Errorf("there is not so much %s in space", cargoNames[i])
		}
	}
	return nil
}

// minerals are those that the player sees at somebody else's.
func (c *compiler) minerals(of game.Target) [blocks.TransportCargoTypeCount]int {
	var m game.Minerals
	if of.Kind == game.TargetPlanet {
		p, _ := c.store.Planet(of.Number)
		if seen := surface(p); seen != nil {
			m = *seen
		}
	} else if f, ok := c.store.Fleet(of.Owner, of.Number); ok {
		if seen := cargo(f); seen != nil {
			m = seen.Minerals
		}
	}
	return [blocks.TransportCargoTypeCount]int{m.Ironium, m.Boranium, m.Germanium}
}

func (c *compiler) moveShips(t *game.ShipTransfer) error {
	from, err := c.fleet(t.From)
	if err != nil {
		return err
	}
	ships := map[int]int{}
	for _, m := range t.Ships {
		ships[m.Design] += m.Ships
		if m.Ships < 1 || ships[m.Design] > from.ships[m.Design] {
			return fmt.Errorf("fleet %d does not have %d ships of the design %d", t.From, m.Ships, m.Design)
		}
	}
	if len(ships) == 0 {
		return errors.New("no ship to move")
	}
	to, exists := c.fleets[t.To]
	switch {
	case exists && t.From == t.To:
		return errors.New("ships moved inside a fleet")
	case exists && !near(from, to):
		return errors.New("ships moved to a fleet far away")
	case exists:
		err = c.file.MoveShips(t.To, t.From, ships)
	default:
		if free := c.freeNumber(); t.To != free || free >= maxFleets {
			return fmt.Errorf("the new fleet must have the number %d", free)
		}
		if total(ships) == total(from.ships) {
			return errors.New("all the ships of a fleet moved to a new one")
		}
		to = &squad{place: from.place, ships: map[int]int{}, here: from.here, legs: slices.Clone(from.legs), repeat: from.repeat}
		c.fleets[t.To] = to
		err = c.file.SplitFleet(t.From, t.To, ships)
	}
	if err != nil {
		return err
	}
	for design, count := range ships {
		from.ships[design] -= count
		to.ships[design] += count
	}
	if total(from.ships) == 0 {
		delete(c.fleets, t.From)
	}
	return nil
}

func near(a, b *squad) bool { return a.place.X == b.place.X && a.place.Y == b.place.Y }

func total(ships map[int]int) int {
	sum := 0
	for _, count := range ships {
		sum += count
	}
	return sum
}

// freeNumber is the number that the host gives to the next new fleet.
func (c *compiler) freeNumber() int {
	number := 0
	for c.fleets[number] != nil {
		number++
	}
	return number
}

func (c *compiler) merge(m *game.Merge) error {
	into, err := c.fleet(m.Into)
	if err != nil {
		return err
	}
	for i, number := range m.Fleets {
		other, err := c.fleet(number)
		if err != nil {
			return err
		}
		if number == m.Into || slices.Contains(m.Fleets[:i], number) {
			return fmt.Errorf("fleet %d merged twice, or with itself", number)
		}
		if !near(into, other) {
			return fmt.Errorf("fleet %d is far away", number)
		}
	}
	if err := c.file.MergeFleets(m.Into, m.Fleets...); err != nil {
		return err
	}
	for _, number := range m.Fleets {
		for design, count := range c.fleets[number].ships {
			into.ships[design] += count
		}
		delete(c.fleets, number)
	}
	return nil
}
