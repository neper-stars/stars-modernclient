package rules

import (
	"cmp"
	"errors"
	"fmt"
	"math"
	"slices"

	"github.com/neper-stars/stars-modernclient/engine/game"
)

// Workshop calculates what designs can do, from their parts.
type Workshop struct {
	rules        game.DesignRules
	technologies map[string]*game.Technology
	// rank tells which of two hulls is the better one.
	rank map[string]int
}

// NewWorkshop needs the technologies of the designs, in the order of the game.
func NewWorkshop(technologies []game.Technology, rules game.DesignRules) *Workshop {
	w := &Workshop{rules: rules, technologies: map[string]*game.Technology{}, rank: map[string]int{}}
	for i := range technologies {
		w.technologies[technologies[i].Name], w.rank[technologies[i].Name] = &technologies[i], i
	}
	return w
}

// Check tells why the player cannot build a design now.
func (w *Workshop) Check(b game.Blueprint) error {
	hull, err := w.available(b.Hull)
	if err != nil {
		return err
	}
	if hull.Hull == nil {
		return fmt.Errorf("%q is not a hull", b.Hull)
	}
	if b.Name == "" || len(b.Name) > w.rules.NameLength {
		return fmt.Errorf("a name of %d bytes, not from 1 to %d", len(b.Name), w.rules.NameLength)
	}
	if b.Picture < 0 || b.Picture >= w.rules.Pictures {
		return fmt.Errorf("no picture %d", b.Picture)
	}
	if len(b.Slots) != len(hull.Hull.Slots) {
		return fmt.Errorf("%d slots instead of %d", len(b.Slots), len(hull.Hull.Slots))
	}
	for i, slot := range hull.Hull.Slots {
		fitting := b.Slots[i]
		if fitting.Count < 0 || fitting.Count > slot.Count || slot.Required && fitting.Count != slot.Count {
			return fmt.Errorf("%d parts in the slot %d, which has %d", fitting.Count, i+1, slot.Count)
		}
		if fitting.Count == 0 {
			continue
		}
		part, err := w.available(fitting.Part)
		if err != nil {
			return err
		}
		if part.Part == nil || !slices.Contains(slot.Kinds, part.Part.Kind) {
			return fmt.Errorf("%q does not fit in the slot %d", fitting.Part, i+1)
		}
		if _, refused := hull.Hull.Refuses[fitting.Part]; refused {
			return fmt.Errorf("%q does not fit on this hull", fitting.Part)
		}
	}
	return nil
}

func (w *Workshop) available(name string) (*game.Technology, error) {
	t, ok := w.technologies[name]
	if !ok || t.Research == nil || *t.Research > 0 {
		return nil, fmt.Errorf("the player does not have the technology of %q", name)
	}
	return t, nil
}

const (
	// maxInitiative and the others are where the game stops counting.
	maxInitiative = 63
	maxShields    = 0xFFFF
	maxJamming    = 95
	maxCapacitor  = 255
	// usualSpeed is the one that makes the beams neither better nor worse.
	usualSpeed = 4
	maxSpeed   = 8
	// massPerSpeed is how many kT for each engine slow a ship down by one, in battle.
	massPerSpeed = 70
)

// detections is how much of the cloaks still works against a number of detectors, in percent (vrgbTachyon in util.c).
var detections = []int{100, 95, 93, 91, 90, 89, 88, 87, 86, 86, 85, 84, 84, 83, 83, 82, 82, 81}

// tally adds up the parts of a design.
type tally struct {
	beams, torpedoes, bombs int
	capacitor               int // in thousandths
	missed                  int // in hundredths of a percent
	thrust, detectors       int
	normal, penetrating     float64
	battleWarp              int
}

// Design tells what a design can do. Unknown parts are an error.
func (w *Workshop) Design(b game.Blueprint) (game.Design, error) {
	base, ok := w.technologies[b.Hull]
	if !ok || base.Hull == nil {
		return game.Design{}, fmt.Errorf("unknown hull %q", b.Hull)
	}
	hull := base.Hull
	d := game.Design{
		Blueprint: b, Class: hull.Class, Cost: hull.Cost, Mass: base.Mass, FuelCapacity: hull.FuelCapacity, CargoCapacity: hull.CargoCapacity,
		Armor: hull.Armor, Initiative: hull.Initiative, Cloak: hull.Cloak, Tanker: hull.Tanker, MaxPopulation: hull.MaxPopulation,
	}
	t := tally{capacitor: 1000, missed: 10000}
	if hull.Scanner != nil {
		t.see(hull.Scanner.Normal, hull.Scanner.Penetrating, 1)
	}
	for _, fitting := range b.Slots {
		if fitting.Count == 0 {
			continue
		}
		technology, ok := w.technologies[fitting.Part]
		if !ok || technology.Part == nil {
			return game.Design{}, fmt.Errorf("unknown part %q", fitting.Part)
		}
		w.add(&d, &t, hull, technology, fitting.Count)
	}
	if d.Engine != nil {
		for _, slot := range hull.Slots {
			if slot.Required {
				d.Engine.Needed += slot.Count
			}
		}
	}
	d.Mines *= hull.MineFactor
	d.Shields = min(d.Shields+d.Shields*w.rules.ShieldBonus/100, maxShields)
	d.Initiative = min(d.Initiative, maxInitiative)
	d.CloakPercent = cloakOf(d.Cloak, 1)
	d.Jamming = 100 - (max(t.missed, 100)+50)/100
	if hull.Starbase {
		d.Cost = w.starbasePrice(d.Cost)
	}
	d.Jamming = min(d.Jamming-d.Jamming*hull.JammingLoss/100, maxJamming)
	d.Scanner = t.scanner(w.rules.ScannerFactor)
	speed := t.speed(&d)
	if d.Engine != nil {
		d.Moves = speed + 2
	}
	if t.capacitor != 1000 {
		t.beams = t.beams * min(t.capacitor/10, maxCapacitor) / 100
	}
	d.Rating = t.bombs + t.torpedoes + t.beams + t.beams*(speed-usualSpeed)/10
	return d, nil
}

func (w *Workshop) add(d *game.Design, t *tally, hull *game.Hull, technology *game.Technology, count int) {
	part := technology.Part
	d.Cost = combine(d.Cost, part.Cost, func(all, one int) int { return all + count*one })
	d.Mass += count * technology.Mass
	armor := count * part.Armor
	if part.Kind == game.ArmorPart {
		armor -= (armor*w.rules.ArmorLoss + 99) / 100
	}
	d.Armor += armor
	d.Shields += count * part.Shields
	d.FuelCapacity += count * part.FuelCapacity
	d.CargoCapacity += count * part.CargoCapacity
	d.Cloak += count * part.Cloak
	d.Initiative += count * part.Initiative
	d.Robots += count * part.Robots
	d.Mines += count * part.Mines
	d.Colonizes = d.Colonizes || part.Colonizes
	d.Jumps = d.Jumps || part.Jumps
	t.thrust += count * part.Thrust
	t.detectors += count * part.Detectors
	for range count {
		t.capacitor = t.capacitor * (100 + part.Capacitor) / 100
		t.missed = t.missed * (100 - part.Jamming) / 100
	}
	if s := part.Scanner; s != nil {
		t.see(s.Normal, s.Penetrating, count)
	}
	if e := part.Engine; e != nil {
		t.battleWarp = e.BattleWarp
		if d.Engine == nil {
			d.Engine = &game.Engine{Burns: e.Burns, Steady: e.Steady, Safe: e.Safe}
		}
		d.Engine.Count += count
	}
	if weapon := part.Weapon; weapon != nil {
		t.arm(part.Kind, weapon, count)
		if weapon.SweepRange != nil {
			reach := *weapon.SweepRange
			if hull.Starbase {
				reach++
			}
			d.Sweeps += count * weapon.Power * reach * reach
		}
	}
}

func (t *tally) arm(kind game.PartKind, weapon *game.PartWeapon, count int) {
	power := weapon.Power * count
	switch kind {
	case game.BeamPart:
		power = power * (weapon.Range + 3) / 4
		if weapon.Sapper {
			power /= 3
		}
		t.beams += power
	case game.TorpedoPart:
		t.torpedoes += power * (weapon.Range - 2) / 2
	default:
		t.bombs += 2 * power
	}
}

// see adds scanners. The range of all is the fourth root of the sum of the fourth powers.
func (t *tally) see(normal, penetrating, count int) {
	t.normal += math.Pow(float64(normal), 4) * float64(count)
	t.penetrating += math.Pow(float64(penetrating), 4) * float64(count)
}

func (t *tally) scanner(factor int) *game.DesignScanner {
	normal := int(math.Sqrt(math.Sqrt(t.normal)))
	if normal == 0 {
		return nil
	}
	return &game.DesignScanner{
		Normal: normal * factor, Penetrating: int(math.Sqrt(math.Sqrt(t.penetrating))), Cloaks: detections[min(t.detectors, len(detections)-1)],
	}
}

// speed is SpdOfShip in battle.c, for a ship without cargo.
func (t *tally) speed(d *game.Design) int {
	if d.Engine == nil {
		return 0
	}
	return max(0, min(maxSpeed, t.battleWarp-4+(t.thrust+1)/2-d.Mass/massPerSpeed/d.Engine.Count))
}

func combine(a, b game.Cost, f func(a, b int) int) game.Cost {
	return game.Cost{
		Minerals:  game.Minerals{Ironium: f(a.Ironium, b.Ironium), Boranium: f(a.Boranium, b.Boranium), Germanium: f(a.Germanium, b.Germanium)},
		Resources: f(a.Resources, b.Resources),
	}
}

func (w *Workshop) starbasePrice(cost game.Cost) game.Cost {
	return combine(cost, cost, func(c, _ int) int {
		c -= c * w.rules.StarbaseDiscount / 100
		return c - c/2
	})
}

// StarbaseCost is what a planet pays for a starbase in the place of another one.
func (w *Workshop) StarbaseCost(b, present game.Blueprint) game.Cost {
	cost, before := w.parts(b), w.parts(present)
	if b.Hull == present.Hull {
		return w.starbasePrice(w.refitCost(cost, b, present))
	}
	return w.starbasePrice(combine(cost, before, func(now, before int) int { return max(now/2, now-before/2) }))
}

// parts is the price of a hull with all that it holds.
func (w *Workshop) parts(b game.Blueprint) game.Cost {
	cost := w.costOf(b.Hull, 1)
	for _, fitting := range b.Slots {
		cost = combine(cost, w.costOf(fitting.Part, fitting.Count), func(a, b int) int { return a + b })
	}
	return cost
}

func (w *Workshop) costOf(name string, count int) game.Cost {
	cost := game.Cost{}
	if t, ok := w.technologies[name]; ok && t.Hull != nil {
		cost = t.Hull.Cost
	} else if ok && t.Part != nil {
		cost = t.Part.Cost
	}
	return combine(cost, cost, func(c, _ int) int { return c * count })
}

// refitCost is for a starbase of the same hull: the parts that change are paid in part, the others are not.
func (w *Workshop) refitCost(cost game.Cost, b, present game.Blueprint) game.Cost {
	cost = combine(cost, w.costOf(b.Hull, 1), func(all, hull int) int { return all - hull })
	for i, now := range b.Slots {
		if i >= len(present.Slots) || now.Count == 0 || present.Slots[i].Count == 0 {
			continue
		}
		was := present.Slots[i]
		least, credit := 0, 10
		switch {
		case w.kind(was.Part) != w.kind(now.Part):
			least, credit = 3, 7
		case was.Part != now.Part:
			least, credit = 2, 8
		}
		saved := combine(w.costOf(now.Part, now.Count), w.costOf(was.Part, was.Count), func(now, old int) int {
			return now - max(least*now/10, now-credit*old/10)
		})
		cost = combine(cost, saved, func(c, s int) int { return max(0, c-s) })
	}
	return cost
}

func (w *Workshop) kind(name string) game.PartKind {
	if t, ok := w.technologies[name]; ok && t.Part != nil {
		return t.Part.Kind
	}
	return ""
}

// StarbaseName is the one in a queue, which tells whether it replaces something better.
func (w *Workshop) StarbaseName(b, present game.Blueprint) string {
	switch cmp.Compare(w.rank[b.Hull], w.rank[present.Hull]) {
	case -1:
		return b.Name + " (downgrade)"
	case 1:
		return b.Name + " (upgrade)"
	}
	return b.Name
}

// Dock tells whether a starbase can build a ship of this mass.
func (w *Workshop) Dock(present game.Blueprint, mass int) bool {
	t, ok := w.technologies[present.Hull]
	return ok && t.Hull != nil && (t.Hull.Dock == nil || *t.Hull.Dock > 0 && *t.Hull.Dock >= mass)
}

// Offers are the ships and the starbases that a planet can build, in the order of the game. `present` is its starbase,
// nil without any.
func (w *Workshop) Offers(ships, starbases []game.Design, present *game.Design) []game.Buildable {
	list := []game.Buildable{}
	for _, d := range ships {
		if present != nil && !d.Received && w.Dock(present.Blueprint, d.Mass) {
			list = append(list, game.Buildable{
				Product: game.Product{Kind: game.ProductShip, Design: d.ID}, Name: d.Name, Cost: d.Cost, InLine: w.rules.InLine,
			})
		}
	}
	for _, d := range starbases {
		if !d.Received && (present == nil || present.ID != d.ID) {
			one := 1
			offer := game.Buildable{Product: game.Product{Kind: game.ProductStarbase, Design: d.ID}, InLine: w.rules.InLine, Limit: &one}
			offer.Name, offer.Cost = w.Starbase(d, present)
			list = append(list, offer)
		}
	}
	return list
}

// Starbase is the name and the cost of a starbase in a queue.
func (w *Workshop) Starbase(d game.Design, present *game.Design) (string, game.Cost) {
	if present == nil {
		return d.Name, d.Cost
	}
	return w.StarbaseName(d.Blueprint, present.Blueprint), w.StarbaseCost(d.Blueprint, present.Blueprint)
}

// isDesign is true for the products that Offers gives.
func isDesign(p game.Product) bool {
	return p.Kind == game.ProductShip || p.Kind == game.ProductStarbase
}

func productOf(id game.DesignID) game.Product {
	if id.Starbase {
		return game.Product{Kind: game.ProductStarbase, Design: id.Number}
	}
	return game.Product{Kind: game.ProductShip, Design: id.Number}
}

func (w *world) designList(id game.DesignID) (list *[]game.Design, most int) {
	if id.Starbase {
		return &w.StarbaseDesigns, w.DesignRules.Starbases
	}
	return &w.Designs, w.DesignRules.Ships
}

func (w *world) changeDesign(change *game.DesignChange) error {
	list, most := w.designList(change.DesignID)
	if change.Number < 0 || change.Number >= most {
		return fmt.Errorf("design %d, and the player can have %d of them", change.Number, most)
	}
	shop := NewWorkshop(w.Technologies, w.DesignRules)
	if err := shop.Check(change.Blueprint); err != nil {
		return err
	}
	d, err := shop.Design(change.Blueprint)
	if err != nil {
		return err
	}
	if shop.technologies[change.Hull].Hull.Starbase != change.Starbase {
		return fmt.Errorf("%q is not for this kind of design", change.Hull)
	}
	d.ID, d.Owner = change.Number, w.Player
	i, exists := slices.BinarySearchFunc(*list, d.ID, func(d game.Design, id int) int { return cmp.Compare(d.ID, id) })
	switch {
	case exists && ((*list)[i].Existing > 0 || (*list)[i].Permanent):
		return fmt.Errorf("design %d is in use", d.ID)
	case exists:
		(*list)[i] = d
	default:
		*list = slices.Insert(*list, i, d)
	}
	// What was done for the old one is lost
	product := productOf(change.DesignID)
	for _, p := range w.owned {
		if base := w.starbaseOf(p); !change.Starbase && (base == nil || !shop.Dock(base.Blueprint, d.Mass)) {
			p.Economy.Queue = slices.DeleteFunc(p.Economy.Queue, func(line game.Production) bool { return line.Product == product })
		}
		for j := range p.Economy.Queue {
			line := &p.Economy.Queue[j]
			if line.Product == product {
				line.Percent = 0
			}
		}
	}
	w.offer(shop)
	return nil
}

func (w *world) deleteDesign(id game.DesignID) error {
	list, _ := w.designList(id)
	i := slices.IndexFunc(*list, func(d game.Design) bool { return d.ID == id.Number })
	if i < 0 {
		return fmt.Errorf("design %d does not exist", id.Number)
	}
	if (*list)[i].Permanent {
		return errors.New("this design cannot be deleted")
	}
	for _, p := range w.owned {
		if id.Starbase && p.Economy.Starbase != nil && p.Economy.Starbase.Design == id.Number {
			loseStarbase(p)
		}
		p.Economy.Queue = slices.DeleteFunc(p.Economy.Queue, func(line game.Production) bool { return line.Product == productOf(id) })
	}
	if !id.Starbase {
		w.loseShips(id.Number)
	}
	*list = slices.Delete(*list, i, i+1)
	w.offer(NewWorkshop(w.Technologies, w.DesignRules))
	return nil
}

// loseStarbase also empties the queue of what needed it (DestroyAllIshdefSB in ship.c).
func loseStarbase(p *game.Planet) {
	p.Starbase, p.StarbaseDesign, p.StarbaseID, p.Economy.Starbase = false, "", nil, nil
	packet := func(product game.Product, auto bool) bool {
		switch product.Kind {
		case game.ProductIronium, game.ProductBoranium, game.ProductGermanium, game.ProductMixedPacket:
			return !auto
		default:
			return false
		}
	}
	p.Economy.Products = slices.DeleteFunc(p.Economy.Products, func(b game.Buildable) bool { return packet(b.Product, b.Auto) })
	p.Economy.Queue = slices.DeleteFunc(p.Economy.Queue, func(line game.Production) bool {
		return line.Kind == game.ProductShip || packet(line.Product, line.Auto)
	})
	for i := range p.Economy.Queue {
		if p.Economy.Queue[i].Kind == game.ProductStarbase {
			p.Economy.Queue[i].Percent = 0
		}
	}
}

// loseShips takes them from all fleets, with their share of the cargo.
func (w *world) loseShips(design int) {
	gone := []int{}
	for _, f := range w.fleets {
		i := slices.IndexFunc(f.Composition, func(s game.Squadron) bool { return s.Design == design })
		if i < 0 {
			continue
		}
		if len(f.Composition) == 1 {
			gone = append(gone, f.Number)
			continue
		}
		w.complete(f)
		lost := game.Fleet{Orders: &game.Orders{}, Cargo: &game.Cargo{}, Composition: []game.Squadron{f.Composition[i]}}
		w.complete(&lost)
		*f.Cargo = plus(*f.Cargo, negative(shareOf(*f.Cargo, lost.Orders, f.Orders)))
		f.Composition = slices.Delete(f.Composition, i, i+1)
	}
	w.remove(gone...)
}

// offer renews the ships and the starbases that the planets of the player can build, and those in their queues.
func (w *world) offer(shop *Workshop) {
	for _, p := range w.owned {
		others := slices.DeleteFunc(p.Economy.Products, func(b game.Buildable) bool { return isDesign(b.Product) })
		present := w.starbaseOf(p)
		p.Economy.Products = append(shop.Offers(w.Designs, w.StarbaseDesigns, present), others...)
		for i := range p.Economy.Queue {
			line := &p.Economy.Queue[i]
			for _, d := range w.Designs {
				if line.Product == productOf(game.DesignID{Number: d.ID}) {
					line.Name, line.Cost = d.Name, d.Cost
				}
			}
			for _, d := range w.StarbaseDesigns {
				if line.Product == productOf(game.DesignID{Starbase: true, Number: d.ID}) {
					line.Name, line.Cost = shop.Starbase(d, present)
				}
			}
		}
	}
}

// starbaseOf is the design of the starbase of a planet of the player, nil without any.
func (w *world) starbaseOf(p *game.Planet) *game.Design {
	if p.Economy.Starbase == nil {
		return nil
	}
	for i, d := range w.StarbaseDesigns {
		if d.ID == p.Economy.Starbase.Design {
			return &w.StarbaseDesigns[i]
		}
	}
	return nil
}
