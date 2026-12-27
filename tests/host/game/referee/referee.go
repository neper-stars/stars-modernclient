// Package referee compares what the interface promised to a player who gave orders with what the next turn has.
package referee

import (
	"cmp"
	"encoding/json"
	"fmt"
	"math"
	"reflect"
	"slices"
	"strings"

	"github.com/neper-stars/stars-modernclient/engine/game"
	"github.com/neper-stars/stars-modernclient/engine/rules"
)

// Report is what became of the orders of one year.
type Report struct {
	Year int // of the orders
	// Checked is how many times each thing was compared.
	Checked     map[string]int
	Differences []Difference
}

// Difference is something that is not as promised.
type Difference struct {
	Check, Subject, Expected, Got string
	// Reason is what the game or the orders say about it, empty when nothing does: then somebody must look.
	Reason string
}

// String is for logs.
func (d Difference) String() string {
	text := fmt.Sprintf("%s: %s: expected %s, got %s", d.Check, d.Subject, d.Expected, d.Got)
	if d.Reason != "" {
		text += " (" + d.Reason + ")"
	}
	return text
}

// roundingError is how far from its exact place a fleet can be, in light-years: positions are whole numbers.
const roundingError = 1.5

type referee struct {
	report   *Report
	promised *game.Turn
	after    *game.Turn
	planets  map[int]*game.Planet // of the next turn
	fleets   map[int]*game.Fleet  // of the player in the next turn
	// lucky and luckyBudget are the promised planets and research if one more kT of each mineral is mined. The host draws it at random from what the
	// forecasts round down (EstMineralsMined in mine.c of the original).
	lucky       map[int]*game.Planet
	luckyBudget int
	// landed is how many colonists the fleets that arrive leave on each planet. Unknown is for the planets where other
	// orders move colonists.
	landed  map[int]int
	unknown map[int]bool
}

// Compare needs two turns that follow each other, and the orders given in the first one.
func Compare(before *game.Turn, orders []game.Order, after *game.Turn) (*Report, error) {
	if after.Year != before.Year+1 {
		return nil, fmt.Errorf("%d does not follow %d", after.Year, before.Year)
	}
	changes, err := rules.Preview(before, orders)
	if err != nil {
		return nil, err
	}
	r := &referee{
		report: &Report{Year: before.Year, Checked: map[string]int{}}, promised: with(before, changes), after: after,
		lucky: map[int]*game.Planet{}, planets: map[int]*game.Planet{}, fleets: map[int]*game.Fleet{}, landed: map[int]int{}, unknown: map[int]bool{},
	}
	for i := range after.Planets {
		r.planets[after.Planets[i].ID] = &after.Planets[i]
	}
	for i := range after.Fleets {
		if f := &after.Fleets[i]; f.Owner == after.Player {
			r.fleets[f.Number] = f
		}
	}
	lucky, err := withMore(r.promised)
	if err != nil {
		return nil, err
	}
	r.luckyBudget = lucky.Research.Budget
	for i := range lucky.Planets {
		r.lucky[lucky.Planets[i].ID] = &lucky.Planets[i]
	}
	r.research()
	r.designs("ship", r.promised.Designs, after.Designs)
	r.designs("starbase", r.promised.StarbaseDesigns, after.StarbaseDesigns)
	r.battlePlans()
	r.check("relations", "all", r.promised.Diplomacy, after.Diplomacy, nil)
	for i := range r.promised.Fleets {
		if f := &r.promised.Fleets[i]; f.Owner == before.Player {
			r.fleet(f)
		}
	}
	for i := range r.promised.Planets {
		if p := &r.promised.Planets[i]; p.Economy != nil {
			r.planet(p)
		}
	}
	return r.report, nil
}

// with is the turn as the interface shows it with these changes.
func with(turn *game.Turn, changes *game.Changes) *game.Turn {
	result := *turn
	result.Research, result.Colonies = changes.Research, changes.Colonies
	result.Designs, result.StarbaseDesigns, result.BattlePlans = changes.Designs, changes.StarbaseDesigns, changes.BattlePlans
	result.Diplomacy.Relations = changes.Relations
	result.Planets = slices.Clone(turn.Planets)
	for i, p := range result.Planets {
		if at := slices.IndexFunc(changes.Planets, func(c game.Planet) bool { return c.ID == p.ID }); at >= 0 {
			result.Planets[i] = changes.Planets[at]
		}
	}
	result.Fleets = slices.Clone(changes.Fleets)
	for _, f := range turn.Fleets {
		changed := func(c game.Fleet) bool { return c.Owner == f.Owner && c.Number == f.Number }
		if f.Owner == turn.Player && slices.Contains(changes.Gone, f.Number) || slices.ContainsFunc(changes.Fleets, changed) {
			continue
		}
		result.Fleets = append(result.Fleets, f)
	}
	return &result
}

func withMore(turn *game.Turn) (*game.Turn, error) {
	data, err := json.Marshal(turn)
	if err != nil {
		return nil, err
	}
	var more game.Turn
	if err := json.Unmarshal(data, &more); err != nil {
		return nil, err
	}
	for _, p := range more.Planets {
		if p.Economy != nil {
			p.Surface.Ironium++
			p.Surface.Boranium++
			p.Surface.Germanium++
		}
	}
	rules.Forecast(&more)
	return &more, nil
}

func (r *referee) check(what, subject string, expected, got any, reason func() string) {
	r.report.Checked[what]++
	if reflect.DeepEqual(expected, got) {
		return
	}
	d := Difference{Check: what, Subject: subject, Expected: fmt.Sprintf("%+v", expected), Got: fmt.Sprintf("%+v", got)}
	if reason != nil {
		d.Reason = reason()
	}
	r.report.Differences = append(r.report.Differences, d)
}

// told is what the messages of the new turn say of something, with one of these words. Without words, all of them.
func (r *referee) told(name string, words ...string) string {
	for _, m := range r.after.Messages {
		if strings.Contains(m.Text, name) &&
			(len(words) == 0 || slices.ContainsFunc(words, func(word string) bool { return strings.Contains(m.Text, word) })) {
			return m.Text
		}
	}
	return ""
}

// scrapped is what the messages say of the fleets that became minerals. The queues of that year can use them.
func (r *referee) scrapped() string { return r.told("has been dismantled for", "starbase") }

func (r *referee) battle(at game.Point) string {
	for _, b := range r.after.Battles {
		if b.Point == at {
			return "there was a battle"
		}
	}
	return ""
}

func (r *referee) research() {
	promised, now := r.promised.Research, r.after.Research
	r.check("research: percent", "research", promised.Percent, now.Percent, nil)
	r.check("research: resources", "research", promised.Budget, now.LastYear, func() string {
		// Each planet can have this luck or not
		if min(promised.Budget, r.luckyBudget) <= now.LastYear && now.LastYear <= max(promised.Budget, r.luckyBudget) {
			return luck
		}
		return r.scrapped()
	})
	r.check("new colonies", "template", r.promised.Colonies.Colonies, r.after.Colonies.Colonies, nil)
	for i, field := range promised.Fields {
		if field.Name != promised.Current || field.Years == nil {
			continue
		}
		learned := now.Fields[i].Level > field.Level
		r.check("research: years", string(field.Name), *field.Years == 1, learned, func() string { return r.told(string(field.Name[1:]), "strange artifact") })
		if !learned {
			r.check("research: field", string(field.Name), promised.Current, now.Current, nil)
		} else if promised.Next != game.SameField && promised.Next != game.LowestField {
			r.check("research: next field", string(field.Name), promised.Next, now.Current, nil)
		}
	}
}

// designs compares what does not depend on the technology of the player, that makes the parts cheaper.
func (r *referee) designs(kind string, promised, now []game.Design) {
	drawn := map[int]*game.Design{}
	for i := range now {
		drawn[now[i].ID] = &now[i]
	}
	for i := range promised {
		p := &promised[i]
		n := drawn[p.ID]
		delete(drawn, p.ID)
		r.check("design: exists", kind+" "+p.Name, true, n != nil, nil)
		if n == nil {
			continue
		}
		r.check("design: parts", kind+" "+p.Name, p.Blueprint, n.Blueprint, nil)
		r.check("design: figures", kind+" "+p.Name, figures(p), figures(n), nil)
		r.check("design: built", kind+" "+p.Name, true, n.Built >= p.Built, nil)
	}
	for _, n := range drawn {
		r.check("design: deleted", kind+" "+n.Name, false, true, nil)
	}
}

// battlePlans compares their order and what they say: their IDs change each year.
func (r *referee) battlePlans() {
	strategies := func(turn *game.Turn) []game.Strategy {
		list := []game.Strategy{}
		for _, p := range turn.BattlePlans {
			list = append(list, p.Strategy)
		}
		return list
	}
	r.check("battle plans", "all", strategies(r.promised), strategies(r.after), nil)
}

func battlePlan(turn *game.Turn, f *game.Fleet) string {
	for _, p := range turn.BattlePlans {
		if p.ID == f.Orders.BattlePlan {
			return p.Name
		}
	}
	return ""
}

func figures(d *game.Design) map[string]int {
	return map[string]int{
		"mass": d.Mass, "fuel": d.FuelCapacity, "cargo": d.CargoCapacity, "armor": d.Armor, "shields": d.Shields, "rating": d.Rating,
		"cloak": d.CloakPercent, "jamming": d.Jamming, "initiative": d.Initiative, "moves": d.Moves,
	}
}

func (r *referee) planet(p *game.Planet) {
	now := r.planets[p.ID]
	trouble := func() string {
		return cmp.Or(r.battle(p.Point), r.told(p.Name, "bomb", "invade", "attack", "died", "killed", "packet", "comet", "dismantle"))
	}
	r.check("planet: owner", p.Name, true, now.Economy != nil, trouble)
	if now.Economy == nil {
		return
	}
	promised, economy := p.Economy, now.Economy
	r.check("planet: leftovers to research", p.Name, promised.ResearchGetsLeftovers, economy.ResearchGetsLeftovers, nil)
	r.check("planet: route", p.Name, promised.Route, economy.Route, nil)
	r.check("planet: packets", p.Name, promised.Packets, economy.Packets, nil)
	if !r.unknown[p.ID] {
		r.check("planet: population", p.Name, p.Population+promised.Growth+r.landed[p.ID], now.Population, func() string {
			if *p.Environment != *now.Environment {
				return "it was terraformed before the births"
			}
			return trouble()
		})
	}
	r.check("planet: queue", p.Name, "", queueTrouble(promised.Queue, economy.Queue), func() string {
		if queueTrouble(r.lucky[p.ID].Economy.Queue, economy.Queue) == "" {
			return luck
		}
		return trouble()
	})
	r.built("mines", p, game.ProductMine, p.Installations.Mines, now.Installations.Mines, trouble)
	r.built("factories", p, game.ProductFactory, p.Installations.Factories, now.Installations.Factories, trouble)
	r.built("defenses", p, game.ProductDefense, p.Installations.Defenses, now.Installations.Defenses, trouble)
}

// built compares the installations with the forecasts of the queue.
func (r *referee) built(name string, p *game.Planet, kind game.ProductKind, before, now int, trouble func() string) {
	between := builds(p, kind, before)
	got := between
	if !between.has(now) {
		got = span{now, now}
	}
	r.check("planet: "+name, p.Name, between, got, func() string {
		if builds(r.lucky[p.ID], kind, before).has(now) {
			return luck
		}
		return trouble()
	})
}

const luck = "one more kT was mined"

type span struct{ Least, Most int }

func (s span) has(n int) bool { return s.Least <= n && n <= s.Most }

// builds is how many installations there can be after what the queue builds in a year.
func builds(p *game.Planet, kind game.ProductKind, before int) span {
	least, most := before, before
	for _, line := range p.Economy.Queue {
		if line.Kind != kind || line.First != 1 {
			continue
		}
		most += line.Count
		if line.Last == 1 && !line.Auto {
			least += line.Count
		} else {
			least++
		}
	}
	return span{least, most}
}

// queueTrouble is empty when the queue is what remains of the promised one: what was to be complete is gone, and the
// rest is there in the same order. An automatic line can leave one product that is not complete before it.
func queueTrouble(promised, now []game.Production) string {
	at := 0
	for _, line := range promised {
		if !line.Auto && line.First == 1 && line.Last == 1 {
			continue
		}
		for at < len(now) && now[at].QueueItem != line.QueueItem && !now[at].Auto && now[at].Count == 1 && now[at].Percent > 0 && line.Auto {
			at++
		}
		if at == len(now) {
			return fmt.Sprintf("without %d %s", line.Count, line.Name)
		}
		item := now[at]
		at++
		switch {
		case item.Product != line.Product || item.Auto != line.Auto:
			return fmt.Sprintf("%d %s in the place of %d %s", item.Count, item.Name, line.Count, line.Name)
		case line.Auto || line.First != 1:
			if item.Count != line.Count {
				return fmt.Sprintf("%d %s, not %d", item.Count, item.Name, line.Count)
			}
		case item.Count >= line.Count:
			return fmt.Sprintf("still %d %s", item.Count, item.Name)
		}
	}
	if at < len(now) {
		return fmt.Sprintf("%d %s too", now[at].Count, now[at].Name)
	}
	return ""
}

func (r *referee) fleet(f *game.Fleet) {
	now := r.fleets[f.Number]
	trouble := func() string {
		for _, p := range []*game.Fleet{f, now} {
			if p == nil {
				continue
			}
			if text := r.battle(p.Point); text != "" {
				return text
			}
		}
		text := r.told(f.Name)
		if strings.Contains(text, "run out of fuel") {
			return "" // the forecast was wrong
		}
		return text
	}
	planet := r.orbited(f.Point)
	if f.Orders.Here != nil && moves(f.Orders.Here) && planet != nil {
		r.unknown[planet.ID] = true
	}
	arrives := false
	var first game.Waypoint
	if len(f.Route) > 0 {
		first = f.Route[0]
		arrives = first.Years != nil && *first.Years == 1 && !first.Stargate
	}
	if arrives && first.To.Kind == game.TargetPlanet && first.Task != nil && r.ends(f, first, now) {
		return
	}
	if f.Orders.Here != nil && (f.Orders.Here.Kind == game.TaskMerge || f.Orders.Here.Kind == game.TaskScrap || f.Orders.Here.Kind == game.TaskColonize) {
		return // it is no more, or it could not
	}
	r.check("fleet: exists", f.Name, true, now != nil, trouble)
	if now == nil {
		return
	}
	r.check("fleet: name", fmt.Sprintf("fleet %d", f.Number+1), f.Name, now.Name, trouble)
	r.check("fleet: ships", f.Name, ships(f), ships(now), trouble)
	r.check("fleet: battle plan", f.Name, battlePlan(r.promised, f), battlePlan(r.after, now), trouble)
	if f.Orders.Here != nil && f.Orders.Here.Kind == game.TaskPatrol {
		return // it chooses where it goes
	}
	r.check("fleet: repeats", f.Name, f.Orders.Repeat, now.Orders.Repeat, trouble)
	if len(f.Route) == 0 {
		r.check("fleet: stays", f.Name, f.Point, now.Point, trouble)
		r.check("fleet: route", f.Name, []game.Leg{}, legs(now.Route), trouble)
		r.cargo(f, now, f.Orders.Here, trouble)
		return
	}
	if first.To.Kind != game.TargetPlanet && first.To.Kind != game.TargetSpace || first.Stargate {
		return // what moves is not where it was
	}
	if first.Fuel > f.Cargo.Fuel {
		trouble = func() string { return "not enough fuel, as announced" }
	}
	rest := f.Route
	if arrives {
		r.check("fleet: arrives", f.Name, first.Point, now.Point, trouble)
		rest = f.Route[1:]
	} else {
		r.moves(f, first, now, trouble)
	}
	if arrives && f.Orders.Repeat {
		rest = append(slices.Clone(rest), first)
	}
	r.check("fleet: route", f.Name, legs(rest), legs(now.Route), trouble)
	r.check("fleet: enough fuel", f.Name, true, now.Cargo.Fuel >= min(f.Orders.FuelCapacity, f.Cargo.Fuel-first.Fuel), trouble)
	switch {
	case f.Orders.Here != nil && moves(f.Orders.Here):
		// Both tasks can change the cargo
	case arrives:
		r.cargo(f, now, first.Task, trouble)
	default:
		r.cargo(f, now, nil, trouble)
	}
}

// moves checks a flight of several years.
func (r *referee) moves(f *game.Fleet, to game.Waypoint, now *game.Fleet, trouble func() string) {
	whole := rules.Distance(to.X-f.X, to.Y-f.Y)
	year := float64(to.Warp * to.Warp)
	place := game.Point{
		X: f.X + int(math.Round(float64(to.X-f.X)*year/whole)),
		Y: f.Y + int(math.Round(float64(to.Y-f.Y)*year/whole)),
	}
	if rules.Distance(now.X-place.X, now.Y-place.Y) <= roundingError {
		place = now.Point
	}
	r.check("fleet: flies", f.Name, place, now.Point, trouble)
}

// ends checks the tasks after which the fleet is no more, and reports whether it was one of them.
func (r *referee) ends(f *game.Fleet, at game.Waypoint, now *game.Fleet) bool {
	planet := r.planets[at.To.Number]
	reason := func() string { return cmp.Or(r.battle(at.Point), r.told(f.Name), r.told(planet.Name)) }
	switch at.Task.Kind { //nolint:exhaustive // the fleet stays after the others
	case game.TaskColonize:
		r.check("task: colonize", planet.Name, true, planet.Economy != nil, reason)
		r.check("task: colonize, the ships are used", f.Name, true, now == nil, reason)
		if planet.Economy != nil && r.promisedPlanet(planet.ID).Economy == nil {
			r.check("task: colonize, population", planet.Name, f.Cargo.Colonists, planet.Population, reason)
			items := []game.QueueItem{}
			for _, line := range planet.Economy.Queue {
				items = append(items, line.QueueItem)
			}
			r.check("task: colonize, template", planet.Name, r.promised.Colonies.Colonies,
				game.Colonies{ResearchGetsLeftovers: planet.Economy.ResearchGetsLeftovers, Items: items}, reason)
		}
		return true
	case game.TaskScrap:
		r.check("task: scrap", f.Name, true, now == nil, reason)
		return true
	default:
		return false
	}
}

func (r *referee) promisedPlanet(id int) *game.Planet {
	at := slices.IndexFunc(r.promised.Planets, func(p game.Planet) bool { return p.ID == id })
	return &r.promised.Planets[at]
}

func (r *referee) orbited(at game.Point) *game.Planet {
	for i := range r.promised.Planets {
		if r.promised.Planets[i].Point == at {
			return &r.promised.Planets[i]
		}
	}
	return nil
}

// moves is true for a task that changes the cargo.
func moves(task *game.Task) bool {
	return task.Kind == game.TaskTransport || task.Kind == game.TaskColonize || task.Kind == game.TaskScrap
}

// cargo checks a transport task, and that nothing else moves.
func (r *referee) cargo(f, now *game.Fleet, task *game.Task, trouble func() string) {
	planet := r.orbited(now.Point)
	has, holds := amounts(f.Cargo), amounts(now.Cargo)
	orders := map[string]game.Transport{}
	if task != nil && task.Kind == game.TaskTransport {
		for _, t := range task.Transports {
			orders[t.Cargo] = t
		}
	}
	for _, name := range []string{"ironium", "boranium", "germanium", "colonists"} {
		order, ordered := orders[name]
		what, expected := "cargo: kept", has[name]
		switch {
		case !ordered:
		case order.Action == game.UnloadAll:
			what, expected = "task: unload all", 0
		case order.Action == game.UnloadExactly:
			what, expected = "task: unload exactly", max(0, has[name]-order.Amount)
		case order.Action == game.SetAmountTo && order.Amount <= has[name]:
			what, expected = "task: set amount to", order.Amount
		default:
			// How much it loads depends on what the planet has at that time
			r.check("task: load", f.Name+", "+name, true, holds[name] >= has[name], trouble)
			if planet != nil && name == "colonists" {
				r.unknown[planet.ID] = true
			}
			continue
		}
		r.check(what, f.Name+", "+name, expected, holds[name], trouble)
		if planet != nil && name == "colonists" {
			r.landed[planet.ID] += (has[name] - holds[name]) * kiloton
		}
	}
}

// kiloton is how many colonists weigh as much.
const kiloton = 100

// amounts are in kT, as in the orders.
func amounts(c *game.Cargo) map[string]int {
	return map[string]int{"ironium": c.Ironium, "boranium": c.Boranium, "germanium": c.Germanium, "colonists": c.Colonists / kiloton}
}

func ships(f *game.Fleet) map[int]int {
	count := map[int]int{}
	for _, s := range f.Composition {
		count[s.Design] += s.Ships
	}
	return count
}

func legs(route []game.Waypoint) []game.Leg {
	list := []game.Leg{}
	for _, w := range route {
		list = append(list, w.Leg)
	}
	return list
}
