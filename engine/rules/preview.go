package rules

import (
	"fmt"
	"reflect"
	"slices"

	"github.com/neper-stars/stars-modernclient/engine/game"
)

// Forecast fills what a turn says about the future and what follows from the rest: what the fleets of the player can do
// and when they arrive, what their planets make, the schedules of the queues, and the budget and the years of research.
func Forecast(turn *game.Turn) {
	w := newWorld(turn)
	// The names first: routes can go to other fleets
	for _, f := range w.fleets {
		w.complete(f)
	}
	for _, f := range w.fleets {
		w.completeRoute(f)
	}
	race := raceOf(turn)
	turn.Research.Budget = 0
	w.mineAll(race)
	for i := range turn.Planets {
		if p := &turn.Planets[i]; p.Economy != nil {
			completeEconomy(p, race)
			forecastPlanet(p, race, &turn.Research)
		}
	}
	forecastResearch(&turn.Research)
}

// Preview tells what the orders change in the turn, which stays as it is. It does not check all that the server does.
func Preview(turn *game.Turn, list []game.Order) (*game.Changes, error) {
	after, err := follow(turn, list)
	if err != nil {
		return nil, err
	}
	Forecast(after)

	changes := &game.Changes{Planets: []game.Planet{}, Fleets: []game.Fleet{}, Gone: []int{}, Research: after.Research, Colonies: after.Colonies,
		Designs: after.Designs, StarbaseDesigns: after.StarbaseDesigns, BattlePlans: after.BattlePlans, Relations: after.Diplomacy.Relations,
		Packets: after.Packets, Salvages: after.Salvages, Jettisoned: after.Jettisoned, Minefields: after.Minefields}
	for i, p := range after.Planets {
		if !reflect.DeepEqual(p, turn.Planets[i]) {
			changes.Planets = append(changes.Planets, p)
		}
	}
	now := newWorld(after)
	type identity struct{ owner, number int }
	before := map[identity]game.Fleet{}
	for _, f := range turn.Fleets {
		before[identity{f.Owner, f.Number}] = f
	}
	for _, f := range after.Fleets {
		if old, ok := before[identity{f.Owner, f.Number}]; !ok || !reflect.DeepEqual(f, old) {
			changes.Fleets = append(changes.Fleets, f)
		}
	}
	for _, f := range turn.Fleets {
		if _, ok := now.fleets[f.Number]; f.Orders != nil && !ok {
			changes.Gone = append(changes.Gone, f.Number)
		}
	}
	return changes, nil
}

// Plot chooses the warp of a leg of a route, after other orders. In a hurry, the fleet goes as fast as its fuel
// allows, even if it cannot come back.
func Plot(turn *game.Turn, list []game.Order, route game.Route, leg int, hurry bool) (*game.Route, error) {
	after, err := follow(turn, append(slices.Clone(list), game.Order{Route: &route}))
	if err != nil {
		return nil, err
	}
	if leg < 0 || leg >= len(route.Legs) {
		return nil, fmt.Errorf("%w: no leg %d", game.ErrInvalidOrder, leg)
	}
	w := newWorld(after)
	f := w.fleets[route.Fleet]
	w.complete(f)
	route.Legs = slices.Clone(route.Legs)
	warp := w.bestWarp(f, leg, hurry)
	route.Legs[leg].Warp, route.Legs[leg].Stargate = warp, false
	if warp == stargateWarp {
		route.Legs[leg].Warp, route.Legs[leg].Stargate = 0, true
	}
	return &route, nil
}

// queueOf completes the lines of an order. What was already spent for a product stays with its first line.
func queueOf(economy *game.Economy, items []game.QueueItem) ([]game.Production, error) {
	queue := make([]game.Production, 0, len(items))
	var started []game.Production
	for _, line := range economy.Queue {
		if line.Percent > 0 {
			started = append(started, line)
		}
	}
	for _, item := range items {
		if item.Count < 1 {
			return nil, fmt.Errorf("%d of %q", item.Count, item.Kind)
		}
		line := game.Production{QueueItem: item}
		same := func(product game.Product, auto bool) bool { return product == item.Product && auto == item.Auto }
		if i := slices.IndexFunc(economy.Products, func(p game.Buildable) bool { return same(p.Product, p.Auto) }); i >= 0 {
			line.Name, line.Cost = economy.Products[i].Name, economy.Products[i].Cost
		} else if i := slices.IndexFunc(economy.Queue, func(p game.Production) bool { return same(p.Product, p.Auto) }); i >= 0 {
			// The planet cannot build more of them
			line.Name, line.Cost = economy.Queue[i].Name, economy.Queue[i].Cost
		} else {
			return nil, fmt.Errorf("the planet cannot build %q (design %d, automatic: %t)", item.Kind, item.Design, item.Auto)
		}
		if i := slices.IndexFunc(started, func(p game.Production) bool { return same(p.Product, p.Auto) }); i >= 0 {
			line.Percent = started[i].Percent
			started = slices.Delete(started, i, i+1)
		}
		queue = append(queue, line)
	}
	return queue, nil
}

func forecastPlanet(p *game.Planet, race Race, research *game.ResearchStatus) {
	plan := &p.Economy.Plan
	for _, product := range p.Economy.Products {
		if product.Kind == game.ProductAlchemy {
			race.AlchemyCost = product.Cost.Resources
		}
	}
	planet := planetOf(p)
	for i, schedule := range planet.Forecast(race) {
		plan.Queue[i].First, plan.Queue[i].Last = schedule.First, schedule.Last
	}
	research.Budget += planet.ResearchSpending(race)
	plan.Available = p.Economy.Resources
	if !plan.ResearchGetsLeftovers {
		plan.Available -= (p.Economy.Resources*race.ResearchPercent + 50) / 100
	}
}

func forecastResearch(research *game.ResearchStatus) {
	for i := range research.Fields {
		field := &research.Fields[i]
		field.Years = nil
		if field.Needed == nil {
			continue
		}
		if years, ok := ResearchYears(*field.Needed, research.Budget, research.Generalized); ok {
			field.Years = &years
		}
	}
}

func raceOf(turn *game.Turn) Race {
	from := turn.Race
	race := Race{Growth: from.TrueGrowth, ResearchPercent: turn.Research.Percent, ColonistsPerResource: from.ColonistsPerResource / hundred}
	if from.ColonistsPerResource == 0 {
		race.AlternateReality, race.ColonistsPerResource = true, from.EnergyDivisor
	}
	if from.Factories != nil {
		race.FactoryOutput, race.FactoriesOperated = from.Factories.Output, from.Factories.Operated
	}
	if from.Mines != nil {
		race.MineOutput, race.MinesOperated = from.Mines.Output, from.Mines.Operated
	}
	for _, field := range turn.Research.Fields {
		if field.Name == game.Energy {
			race.EnergyTech = field.Level
		}
	}
	return race
}

// hundred is how many colonists the calculations count together.
const hundred = 100

func planetOf(p *game.Planet) Planet {
	economy, plan := p.Economy, &p.Economy.Plan
	planet := Planet{
		Population: p.Population / hundred, PopulationRest: economy.Fractions.Population, MaxPopulation: p.MaxPopulation / hundred,
		Homeworld: p.Homeworld, Fractions: mineralsOf(&economy.Fractions.Concentration),
		Minerals: mineralsOf(p.Surface), Concentrations: mineralsOf(p.Concentration),
		SendsPackets:          plan.Packets != nil && economy.Starbase != nil && economy.Starbase.Driver > 0,
		ResearchGetsLeftovers: plan.ResearchGetsLeftovers,
		OrbitingMines:         economy.OrbitingMines,
	}
	if p.Value != nil {
		planet.Value = *p.Value
	}
	if p.Installations != nil {
		planet.Mines, planet.Factories, planet.Defenses = p.Installations.Mines, p.Installations.Factories, p.Installations.Defenses
	}
	if now, best := p.Environment, p.Terraformed; now != nil && best != nil {
		planet.Terraformable = apart(now.Gravity, best.Environment.Gravity) + apart(now.Temperature, best.Environment.Temperature) +
			apart(now.Radiation, best.Environment.Radiation)
	}
	for _, line := range plan.Queue {
		planet.Queue = append(planet.Queue, Item{
			Kind: kindOf(line.QueueItem), Auto: line.Auto, Count: line.Count, Percent: line.Percent,
			Cost: Cost{Minerals: mineralsOf(&line.Cost.Minerals), Resources: line.Cost.Resources},
		})
	}
	return planet
}

func apart(a, b int) int { return max(a-b, b-a) }

func mineralsOf(m *game.Minerals) Minerals {
	if m == nil {
		return Minerals{}
	}
	return Minerals{m.Ironium, m.Boranium, m.Germanium}
}

// kindOf tells apart the products that change the forecast.
func kindOf(item game.QueueItem) Kind {
	switch item.Kind {
	case game.ProductMine:
		return Mine
	case game.ProductFactory:
		return Factory
	case game.ProductDefense:
		return Defense
	case game.ProductAlchemy:
		return Alchemy
	case game.ProductMinTerraforming:
		return MinTerraform
	case game.ProductTerraforming, game.ProductMaxTerraforming:
		return Terraform
	case game.ProductMixedPacket:
		if item.Auto { // only made with a destination
			return Packet
		}
	}
	return Other
}
