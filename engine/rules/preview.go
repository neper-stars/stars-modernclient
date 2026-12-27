package rules

import (
	"fmt"
	"reflect"
	"slices"

	"github.com/neper-stars/stars-modernclient/engine/game"
)

// Forecast fills what a turn says about the future: the schedules of the queues, and the budget and the years of
// research.
func Forecast(turn *game.Turn) {
	turn.Research.Budget = 0
	race := raceOf(turn)
	for i := range turn.Planets {
		if p := &turn.Planets[i]; p.Economy != nil {
			forecastPlanet(p, &p.Economy.Plan, race, &turn.Research)
		}
	}
	forecastResearch(&turn.Research)
}

// Preview tells what the orders change in the turn, which stays as it is. It does not check all that the server does.
func Preview(turn *game.Turn, list []game.Order) (*game.Changes, error) {
	changes := &game.Changes{Planets: []game.PlanetPlan{}, Research: turn.Research}
	changes.Research.Fields = slices.Clone(turn.Research.Fields)
	changes.Research.Budget = 0

	plans := map[int]*game.Plan{}
	for _, p := range turn.Planets {
		if p.Economy != nil {
			plan := p.Economy.Plan
			plan.Queue = slices.Clone(plan.Queue)
			plans[p.ID] = &plan
		}
	}
	for i, order := range list {
		if err := apply(turn, order, plans, &changes.Research); err != nil {
			return nil, fmt.Errorf("%w: order %d: %w", game.ErrInvalidOrder, i+1, err)
		}
	}

	race := raceOf(turn)
	race.ResearchPercent = changes.Research.Percent
	for i := range turn.Planets {
		p := &turn.Planets[i]
		plan, ok := plans[p.ID]
		if !ok {
			continue
		}
		forecastPlanet(p, plan, race, &changes.Research)
		if !reflect.DeepEqual(*plan, p.Economy.Plan) {
			changes.Planets = append(changes.Planets, game.PlanetPlan{Planet: p.ID, Plan: *plan})
		}
	}
	forecastResearch(&changes.Research)
	return changes, nil
}

func apply(turn *game.Turn, order game.Order, plans map[int]*game.Plan, research *game.ResearchStatus) error {
	switch {
	case order.Research != nil:
		research.Percent, research.Current, research.Next = order.Research.Percent, order.Research.Current, order.Research.Next
	case order.Settings != nil:
		wanted := order.Settings
		plan, ok := plans[wanted.Planet]
		if !ok {
			return fmt.Errorf("planet %d is not one of the player", wanted.Planet)
		}
		plan.ResearchGetsLeftovers, plan.Route, plan.Packets = wanted.ResearchGetsLeftovers, wanted.Route, wanted.Packets
	case order.Production != nil:
		plan, ok := plans[order.Production.Planet]
		if !ok {
			return fmt.Errorf("planet %d is not one of the player", order.Production.Planet)
		}
		i := slices.IndexFunc(turn.Planets, func(p game.Planet) bool { return p.ID == order.Production.Planet })
		queue, err := queueOf(turn.Planets[i].Economy, order.Production.Items)
		if err != nil {
			return err
		}
		plan.Queue = queue
	default:
		return fmt.Errorf("no preview for this order yet")
	}
	return nil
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

func forecastPlanet(p *game.Planet, plan *game.Plan, race Race, research *game.ResearchStatus) {
	for _, product := range p.Economy.Products {
		if product.Kind == game.ProductAlchemy {
			race.AlchemyCost = product.Cost.Resources
		}
	}
	planet := planetOf(p, plan)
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

func planetOf(p *game.Planet, plan *game.Plan) Planet {
	economy := p.Economy
	planet := Planet{
		Population: p.Population / hundred, PopulationRest: economy.Fractions.Population, MaxPopulation: economy.MaxPopulation / hundred,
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
