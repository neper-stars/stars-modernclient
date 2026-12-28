package rules

import (
	"errors"
	"fmt"
	"slices"

	"github.com/neper-stars/stars-modernclient/engine/game"
)

// follow gives a copy of the turn where the orders are done, without what Forecast calculates.
func follow(turn *game.Turn, list []game.Order) (*game.Turn, error) {
	after := clone(turn)
	for i, order := range list {
		// A new fleet moves the others in the list
		if err := newWorld(after).apply(order); err != nil {
			return nil, fmt.Errorf("%w: order %d: %w", game.ErrInvalidOrder, i+1, err)
		}
	}
	return after, nil
}

// clone copies what orders and Forecast can change. The rest is shared.
func clone(turn *game.Turn) *game.Turn {
	after := *turn
	after.Research.Fields = slices.Clone(turn.Research.Fields)
	after.Designs, after.StarbaseDesigns = slices.Clone(turn.Designs), slices.Clone(turn.StarbaseDesigns)
	after.BattlePlans, after.Diplomacy.Relations = slices.Clone(turn.BattlePlans), slices.Clone(turn.Diplomacy.Relations)
	after.Planets = slices.Clone(turn.Planets)
	for i := range after.Planets {
		p := &after.Planets[i]
		p.Surface = copied(p.Surface)
		if p.Economy = copied(p.Economy); p.Economy != nil {
			p.Economy.Queue, p.Economy.Products = slices.Clone(p.Economy.Queue), slices.Clone(p.Economy.Products)
		}
	}
	after.Minefields = slices.Clone(turn.Minefields)
	after.Packets, after.Salvages, after.Jettisoned = slices.Clone(turn.Packets), slices.Clone(turn.Salvages), slices.Clone(turn.Jettisoned)
	after.Fleets = slices.Clone(turn.Fleets)
	for i := range after.Fleets {
		f := &after.Fleets[i]
		f.Composition, f.Route = slices.Clone(f.Composition), slices.Clone(f.Route)
		f.Cargo, f.Orders = copied(f.Cargo), copied(f.Orders)
	}
	return &after
}

func copied[T any](from *T) *T {
	if from == nil {
		return nil
	}
	to := *from
	return &to
}

func (w *world) apply(order game.Order) error {
	switch {
	case order.Research != nil:
		w.Research.Percent, w.Research.Current, w.Research.Next = order.Research.Percent, order.Research.Current, order.Research.Next
		return nil
	case order.Colonies != nil:
		w.Colonies.Colonies = *order.Colonies
		return nil
	case order.Settings != nil:
		wanted := order.Settings
		p, err := w.planet(wanted.Planet)
		if err == nil {
			p.Economy.ResearchGetsLeftovers, p.Economy.Route, p.Economy.Packets = wanted.ResearchGetsLeftovers, wanted.Route, wanted.Packets
		}
		return err
	case order.Production != nil:
		p, err := w.planet(order.Production.Planet)
		if err == nil {
			p.Economy.Queue, err = queueOf(p.Economy, order.Production.Items)
		}
		return err
	case order.Route != nil:
		return w.route(order.Route)
	case order.Rename != nil:
		f, err := w.fleet(order.Rename.Fleet)
		if err == nil {
			f.Name, f.Named = order.Rename.Name, order.Rename.Name != ""
		}
		return err
	case order.Transfer != nil:
		return w.transfer(order.Transfer)
	case order.Gift != nil:
		return w.gift(order.Gift)
	case order.Ships != nil:
		return w.moveShips(order.Ships)
	case order.Merge != nil:
		return w.merge(order.Merge)
	case order.Design != nil:
		return w.changeDesign(order.Design)
	case order.DeleteDesign != nil:
		return w.deleteDesign(*order.DeleteDesign)
	case order.BattlePlan != nil:
		return w.changeBattlePlan(order.BattlePlan)
	case order.DeleteBattlePlan != nil:
		return w.deleteBattlePlan(*order.DeleteBattlePlan)
	case order.UseBattlePlan != nil:
		return w.useBattlePlan(order.UseBattlePlan)
	case order.Relation != nil:
		return ChangeRelation(&w.Diplomacy, *order.Relation)
	case order.Message != nil:
		return CheckLetter(w.Turn, *order.Message)
	case order.Detonate != nil:
		return w.detonate(order.Detonate)
	default:
		return errors.New("no preview for this order")
	}
}

func (w *world) planet(id int) (*game.Planet, error) {
	if p, ok := w.owned[id]; ok {
		return p, nil
	}
	return nil, fmt.Errorf("planet %d is not one of the player", id)
}

func (w *world) fleet(number int) (*game.Fleet, error) {
	if f, ok := w.fleets[number]; ok {
		return f, nil
	}
	return nil, fmt.Errorf("fleet %d is not one of the player", number)
}

func (w *world) route(r *game.Route) error {
	f, err := w.fleet(r.Fleet)
	if err != nil {
		return err
	}
	old := f.Route
	f.Orders.Here, f.Orders.Repeat = r.Here, r.Repeat
	f.Route = make([]game.Waypoint, 0, len(r.Legs))
	for _, leg := range r.Legs {
		if leg.Warp < 0 || leg.Warp > MaxWarp {
			return fmt.Errorf("warp %d", leg.Warp)
		}
		waypoint := game.Waypoint{Point: leg.To.Point, Leg: leg}
		// The player may not see any more what the fleet already follows
		if i := slices.IndexFunc(old, func(w game.Waypoint) bool { return w.To == leg.To }); i >= 0 {
			waypoint.Name = old[i].Name
		}
		f.Route = append(f.Route, waypoint)
	}
	return nil
}

func (w *world) transfer(t *game.CargoTransfer) error {
	f, err := w.fleet(t.Fleet)
	if err != nil {
		return err
	}
	w.complete(f)
	load := t.Load
	other := &game.Cargo{} // of somebody whose cargo the player does not know
	switch t.With.Kind {
	case game.TargetPlanet:
		i := slices.IndexFunc(w.Planets, func(p game.Planet) bool { return p.ID == t.With.Number })
		if i < 0 || w.Planets[i].Point != f.Point {
			return errors.New("transfer of cargo with something far away")
		}
		p := &w.Planets[i]
		if load.Fuel != 0 {
			return errors.New("planets have no fuel")
		}
		if p.Surface != nil {
			other.Minerals = *p.Surface
			defer func() { *p.Surface = other.Minerals }()
		}
		if p.Economy != nil {
			other.Colonists = p.Population
			defer func() { p.Population = other.Colonists }()
		}
		if p.Surface == nil {
			other = nil
		}
	case game.TargetFleet:
		i := slices.IndexFunc(w.Fleets, func(o game.Fleet) bool { return o.Owner == t.With.Owner && o.Number == t.With.Number })
		if i < 0 || w.Fleets[i].Point != f.Point || &w.Fleets[i] == f {
			return errors.New("transfer of cargo with something far away")
		}
		with := &w.Fleets[i]
		other = with.Cargo
		if with.Owner != f.Owner && load.Colonists != 0 {
			return errors.New("transfer of colonists with the fleet of another player")
		}
		if with.Orders != nil {
			w.complete(with)
			if err := fits(with.Cargo, negative(load), with.Orders); err != nil {
				return err
			}
		}
	case game.TargetSpace:
		if t.With.Point != f.Point || !w.isEmpty(f.Point) {
			return errors.New("cargo is only thrown away in deep space")
		}
		if load.Fuel > 0 {
			return errors.New("fuel that was thrown away is lost")
		}
		other = w.jettisoned(f.Point)
	case game.TargetPacket, game.TargetSalvage:
		minerals, capacity := w.mineralsInSpace(t.With, f.Point)
		if minerals == nil {
			return errors.New("transfer of cargo with something far away")
		}
		if load.Colonists != 0 || load.Fuel != 0 {
			return errors.New("only minerals are in space")
		}
		other.Minerals = *minerals
		if after := plus(*other, negative(load)); weight(&after) > max(capacity, weight(other)) {
			return errors.New("more minerals than there is room for")
		}
		defer func() { *minerals = other.Minerals }()
	default:
		return fmt.Errorf("transfer of cargo with %q", t.With.Kind)
	}
	if err := fits(f.Cargo, load, f.Orders); err != nil {
		return err
	}
	if other != nil {
		less := plus(*other, negative(load))
		if lowest(less) < 0 {
			return errors.New("more cargo than there is")
		}
		*other = less
	}
	*f.Cargo = plus(*f.Cargo, load)
	return nil
}

// isEmpty is true without a planet nor minerals: like in the original, a fleet uses those instead of throwing its cargo away.
func (w *world) isEmpty(place game.Point) bool {
	return w.planets[place] == nil &&
		!slices.ContainsFunc(w.Packets, func(p game.Packet) bool { return p.Point == place }) &&
		!slices.ContainsFunc(w.Salvages, func(s game.Salvage) bool { return s.Point == place })
}

func (w *world) jettisoned(place game.Point) *game.Cargo {
	i := slices.IndexFunc(w.Jettisoned, func(j game.Jettisoned) bool { return j.Point == place })
	if i < 0 {
		i = len(w.Jettisoned)
		w.Jettisoned = append(w.Jettisoned, game.Jettisoned{Point: place})
	}
	return &w.Jettisoned[i].Cargo
}

// mineralsInSpace returns nil if this packet or salvage is not there.
func (w *world) mineralsInSpace(t game.Target, place game.Point) (minerals *game.Minerals, capacity int) {
	if t.Kind == game.TargetPacket {
		for i := range w.Packets {
			if p := &w.Packets[i]; p.Owner == t.Owner && p.Number == t.Number && p.Point == place {
				return &p.Minerals, p.Capacity
			}
		}
		return nil, 0
	}
	for i := range w.Salvages {
		if s := &w.Salvages[i]; s.Owner == t.Owner && s.Number == t.Number && s.Point == place {
			return &s.Minerals, s.Capacity
		}
	}
	return nil, 0
}

func (w *world) gift(g *game.Gift) error {
	p, err := w.planet(g.Planet)
	if err != nil {
		return err
	}
	i := slices.IndexFunc(w.Fleets, func(f game.Fleet) bool { return f.Owner == g.To.Owner && f.Number == g.To.Number })
	if g.To.Kind != game.TargetFleet || i < 0 || w.Fleets[i].Orders != nil || w.Fleets[i].Point != p.Point {
		return errors.New("gift to something else than a fleet of another player in orbit")
	}
	gift := game.Cargo{Minerals: g.Minerals}
	left := plus(game.Cargo{Minerals: *p.Surface}, negative(gift))
	if lowest(gift) < 0 || lowest(left) < 0 {
		return errors.New("more minerals than there are")
	}
	*p.Surface = left.Minerals
	if with := w.Fleets[i].Cargo; with != nil {
		*with = plus(*with, gift)
	}
	return nil
}

// fits checks what a fleet has after a transfer.
func fits(has *game.Cargo, load game.Cargo, o *game.Orders) error {
	after := plus(*has, load)
	if lowest(after) < 0 {
		return errors.New("more cargo than the fleet has")
	}
	if after.Fuel > max(o.FuelCapacity, has.Fuel) || weight(&after) > max(o.CargoCapacity, weight(has)) {
		return errors.New("more cargo than the fleet can carry")
	}
	return nil
}

func plus(a, b game.Cargo) game.Cargo {
	return game.Cargo{
		Minerals: game.Minerals{
			Ironium: a.Ironium + b.Ironium, Boranium: a.Boranium + b.Boranium, Germanium: a.Germanium + b.Germanium,
		},
		Colonists: a.Colonists + b.Colonists, Fuel: a.Fuel + b.Fuel,
	}
}

func negative(c game.Cargo) game.Cargo {
	return game.Cargo{
		Minerals:  game.Minerals{Ironium: -c.Ironium, Boranium: -c.Boranium, Germanium: -c.Germanium},
		Colonists: -c.Colonists, Fuel: -c.Fuel,
	}
}

func lowest(c game.Cargo) int {
	return min(c.Ironium, c.Boranium, c.Germanium, c.Colonists, c.Fuel)
}

func (w *world) moveShips(t *game.ShipTransfer) error {
	from, err := w.fleet(t.From)
	if err != nil {
		return err
	}
	w.complete(from)
	moved := game.Fleet{Orders: &game.Orders{}, Cargo: &game.Cargo{}}
	for _, m := range t.Ships {
		i := slices.IndexFunc(from.Composition, func(s game.Squadron) bool { return s.Design == m.Design })
		if i < 0 || m.Ships < 1 || from.Composition[i].Ships < m.Ships {
			return fmt.Errorf("fleet %d does not have %d ships of the design %d", t.From, m.Ships, m.Design)
		}
		rest, squadron := separate(from.Composition[i], m.Ships)
		from.Composition[i] = rest
		moved.Composition = join(moved.Composition, squadron)
		if rest.Ships == 0 {
			from.Composition = slices.Delete(from.Composition, i, i+1)
		}
	}
	if len(moved.Composition) == 0 {
		return errors.New("no ship to move")
	}
	w.complete(&moved)
	share := shareOf(*from.Cargo, moved.Orders, from.Orders)
	*from.Cargo = plus(*from.Cargo, negative(share))

	if to, ok := w.fleets[t.To]; ok {
		if to == from || to.Point != from.Point {
			return errors.New("ships moved to a fleet far away")
		}
		*to.Cargo = plus(*to.Cargo, share)
		for _, s := range moved.Composition {
			to.Composition = join(to.Composition, s)
		}
		if len(from.Composition) == 0 {
			w.remove(t.From)
		}
		return nil
	}
	if len(from.Composition) == 0 {
		return errors.New("all the ships of a fleet moved to a new one")
	}
	*moved.Orders = *from.Orders
	*moved.Cargo = share
	moved.Point, moved.Owner, moved.Number = from.Point, from.Owner, t.To
	moved.Route = slices.Clone(from.Route)
	i := slices.IndexFunc(w.Fleets, func(f game.Fleet) bool {
		return f.Owner > moved.Owner || f.Owner == moved.Owner && f.Number > moved.Number
	})
	if i < 0 {
		i = len(w.Fleets)
	}
	w.Fleets = slices.Insert(w.Fleets, i, moved)
	return nil
}

// join adds ships to those of the same design. The designs stay in their order.
func join(list []game.Squadron, s game.Squadron) []game.Squadron {
	i := slices.IndexFunc(list, func(other game.Squadron) bool { return other.Design >= s.Design })
	switch {
	case i < 0:
		return append(list, s)
	case list[i].Design == s.Design:
		list[i] = together(list[i], s)
		return list
	default:
		return slices.Insert(list, i, s)
	}
}

func damagedShips(s game.Squadron) int {
	return s.Damaged * s.Ships / 100
}

// withDamage gives this damage to some of the ships.
func withDamage(s game.Squadron, damaged, damage int) game.Squadron {
	s.Damaged, s.Damage = 0, 0
	if damaged > 0 {
		s.Damaged, s.Damage = (damaged*100+s.Ships-1)/s.Ships, damage
	}
	return s
}

// separate takes ships from a squadron, the damaged ones first (ship.c of the original, where ships go from a fleet to
// another, like together).
func separate(s game.Squadron, ships int) (rest, taken game.Squadron) {
	damaged := damagedShips(s)
	leaving := min(damaged, ships)
	rest, taken = s, s
	rest.Ships, taken.Ships = s.Ships-ships, ships
	return withDamage(rest, damaged-leaving, s.Damage), withDamage(taken, leaving, s.Damage)
}

// together adds to a squadron ships of the same design.
func together(s, more game.Squadron) game.Squadron {
	present, coming := damagedShips(s), damagedShips(more)
	damage := s.Damage
	s.Ships += more.Ships
	switch {
	case present == 0:
		damage = more.Damage
	case coming > 0:
		// The original divides by all the ships, not by the damaged ones
		damage = (present*s.Damage + coming*more.Damage + s.Ships - 1) / s.Ships
	}
	return withDamage(s, present+coming, damage)
}

// shareOf is the cargo that goes with ships that leave their fleet (FleetTransferCargoBalance in ship.c). `whole` is
// the fleet before that.
func shareOf(cargo game.Cargo, moved, whole *game.Orders) game.Cargo {
	share := game.Cargo{}
	if whole.FuelCapacity > 0 {
		share.Fuel = cargo.Fuel * moved.FuelCapacity / whole.FuelCapacity
	}
	total := weight(&cargo)
	if whole.CargoCapacity == 0 || total == 0 {
		return share
	}
	leaving := total * moved.CargoCapacity / whole.CargoCapacity
	has := [4]int{cargo.Ironium, cargo.Boranium, cargo.Germanium, cargo.Colonists / hundred}
	var goes [4]int
	left := leaving
	for i := range has {
		goes[i] = min(has[i]*leaving/total, left)
		left -= goes[i]
	}
	for i := range has {
		if left > 0 && has[i] > goes[i] {
			goes[i]++
			left--
		}
	}
	share.Minerals = game.Minerals{Ironium: goes[0], Boranium: goes[1], Germanium: goes[2]}
	share.Colonists = goes[3] * hundred
	return share
}

func (w *world) remove(numbers ...int) {
	w.Fleets = slices.DeleteFunc(w.Fleets, func(f game.Fleet) bool { return f.Orders != nil && slices.Contains(numbers, f.Number) })
}

func (w *world) merge(m *game.Merge) error {
	into, err := w.fleet(m.Into)
	if err != nil {
		return err
	}
	for i, number := range m.Fleets {
		other, err := w.fleet(number)
		if err != nil {
			return err
		}
		if other == into || slices.Contains(m.Fleets[:i], number) || other.Point != into.Point {
			return fmt.Errorf("fleet %d cannot be merged", number)
		}
		*into.Cargo = plus(*into.Cargo, *other.Cargo)
		for _, s := range other.Composition {
			into.Composition = join(into.Composition, s)
		}
	}
	w.remove(m.Fleets...)
	return nil
}
