package legacy

import (
	"github.com/neper-stars/houston/blocks"
	"github.com/neper-stars/houston/data"
	"github.com/neper-stars/houston/store"

	"github.com/neper-stars/stars-modernclient/engine/rules"
)

// kinds are the items that the forecast tells apart.
var kinds = map[int]rules.Kind{
	blocks.ProductionItemAutoMines:        rules.Mine,
	blocks.ProductionItemAutoFactories:    rules.Factory,
	blocks.ProductionItemAutoDefenses:     rules.Defense,
	blocks.ProductionItemAutoAlchemy:      rules.Alchemy,
	blocks.ProductionItemAutoMinTerraform: rules.MinTerraform,
	blocks.ProductionItemAutoMaxTerraform: rules.Terraform,
	blocks.ProductionItemAutoPackets:      rules.Packet,
	blocks.ProductionItemFactory:          rules.Factory,
	blocks.ProductionItemMine:             rules.Mine,
	blocks.ProductionItemDefense:          rules.Defense,
	blocks.ProductionItemMineralAlchemy:   rules.Alchemy,
	itemTerraform:                         rules.Terraform,
}

const (
	itemTerraform = 12
	itemGenesis   = 13
)

// forecast tells when each item of the queue of a planet of the player will be built.
func (r reader) forecast(p *store.PlanetEntity) []rules.Schedule {
	if _, ok := r.store.ProductionQueue(p.PlanetNumber); !ok {
		return nil
	}
	return r.withQueue(p).Forecast(r.rulesRace())
}

func (r reader) withQueue(p *store.PlanetEntity) rules.Planet {
	planet := r.rulesPlanet(p)
	queue, ok := r.store.ProductionQueue(p.PlanetNumber)
	if !ok {
		return planet
	}
	for _, item := range queue.Items {
		line := rules.Item{Auto: item.IsAutoItem(), Count: item.Count, Percent: item.CompletePercent, Cost: r.cost(p, item)}
		if !item.IsShipDesign() {
			line.Kind = kinds[item.ItemId]
		}
		planet.Queue = append(planet.Queue, line)
	}
	return planet
}

func (r reader) rulesRace() rules.Race {
	made := r.player.Production
	race := rules.Race{
		Growth:               r.player.GrowthRate,
		ColonistsPerResource: made.ResourcePerColonist,
		FactoryOutput:        made.FactoryProduction,
		MineOutput:           made.MineProduction,
		FactoriesOperated:    made.FactoriesOperate,
		MinesOperated:        made.MinesOperate,
		AlternateReality:     r.player.PRT == blocks.PRTAlternateReality,
		EnergyTech:           r.player.Tech.Energy,
		ResearchPercent:      r.playerBlock().ResearchPercentage,
		AlchemyCost:          r.alchemyCost(),
	}
	if r.player.PRT == blocks.PRTHyperExpansion {
		race.Growth *= 2
	}
	return race
}

func (r reader) rulesPlanet(p *store.PlanetEntity) rules.Planet {
	planet := rules.Planet{
		Population:            int(p.Population / 100),
		PopulationRest:        p.DeltaPop,
		MaxPopulation:         p.MaxPopulation(r.store, r.player) / 100,
		Value:                 r.store.PctPlanetDesirability(p, r.player),
		Homeworld:             p.IsHomeworld,
		Minerals:              rules.Minerals{int(p.Ironium), int(p.Boranium), int(p.Germanium)},
		Concentrations:        rules.Minerals{p.IroniumConc, p.BoraniumConc, p.GermaniumConc},
		Fractions:             rules.Minerals{p.IroniumFraction, p.BoraniumFraction, p.GermaniumFraction},
		Mines:                 p.Mines,
		Factories:             p.Factories,
		Defenses:              p.Defenses,
		SendsPackets:          p.MassDriverDest != 0 && r.safeWarp(p) > 0,
		ResearchGetsLeftovers: p.NoResearch,
	}
	now, best := p.Environment(), p.TerraformedEnvironment(r.player)
	planet.Terraformable = distance(now.Gravity, best.Gravity) + distance(now.Temperature, best.Temperature) + distance(now.Radiation, best.Radiation)
	for _, f := range r.store.FleetsByOwner(p.Owner) {
		// A fleet that has another destination does not count
		if f.X == p.X && f.Y == p.Y && len(f.Waypoints) == 1 && remoteMining(f) {
			planet.OrbitingMines = append(planet.OrbitingMines, r.robots(f))
		}
	}
	return planet
}

func distance(a, b int) int { return max(a-b, b-a) }

// playerBlock has what houston does not copy to its player.
func (r reader) playerBlock() blocks.PlayerBlock {
	for _, b := range r.player.RawBlocks() {
		if p, ok := b.(blocks.PlayerBlock); ok {
			return p
		}
	}
	return blocks.PlayerBlock{}
}

func (r reader) alchemyCost() int {
	if r.player.HasLRT(blocks.LRTMineralAlchemy) {
		return 25
	}
	return 100
}

// cost is GetProductionCosts of the original, for one item.
func (r reader) cost(p *store.PlanetEntity, item store.ProductionItem) rules.Cost {
	if item.IsShipDesign() {
		return r.designCost(p, item.ItemId)
	}
	prt := r.player.PRT
	switch kind := kinds[item.ItemId]; {
	case kind == rules.Factory:
		cost := rules.Cost{Minerals: rules.Minerals{0, 0, 4}, Resources: r.player.Production.FactoryCost}
		if r.playerBlock().FactoriesCost1LessGerm {
			cost.Minerals[2]--
		}
		return cost
	case kind == rules.Mine:
		return rules.Cost{Resources: r.player.Production.MineCost}
	case kind == rules.Defense:
		cost := data.GetPlanetaryDefense(data.DefenseSDI).Cost
		if prt == blocks.PRTInnerStrength {
			return rules.Cost{Minerals: rules.Minerals{cost.Ironium * 3 / 5, cost.Boranium * 3 / 5, cost.Germanium * 3 / 5}, Resources: cost.Resources * 3 / 5}
		}
		return converted(cost)
	case kind == rules.Alchemy:
		return rules.Cost{Resources: r.alchemyCost()}
	case kind == rules.Terraform || kind == rules.MinTerraform:
		cost := 100
		if r.player.HasLRT(blocks.LRTTotalTerraforming) {
			cost = 70
		}
		if prt == blocks.PRTClaimAdjuster {
			cost /= 2
		}
		return rules.Cost{Resources: cost}
	case item.ItemId == itemGenesis:
		return converted(r.player.Traits().TrueGenesisDeviceCost(r.player.Tech))
	case kind == rules.Packet || item.ItemId >= blocks.ProductionItemPacketIronium && item.ItemId <= blocks.ProductionItemPacketMixed:
		return packetCost(prt, item.ItemId)
	}
	scanner := data.GetPlanetaryScanner(item.ItemId - firstScanner + data.PlanetaryScannerViewer50)
	if scanner == nil {
		scanner = data.GetPlanetaryScanner(data.PlanetaryScannerViewer50)
	}
	return converted(scanner.Cost)
}

func packetCost(prt, item int) rules.Cost {
	one, each, resources := 110, 44, 10
	switch prt {
	case blocks.PRTPacketPhysics:
		one, each, resources = 70, 25, 5
	case blocks.PRTInterstellarTraveler:
		one, each = 120, 48
	}
	cost := rules.Cost{Resources: resources}
	if i := item - blocks.ProductionItemPacketIronium; i >= 0 && i < len(cost.Minerals) {
		cost.Minerals[i] = one
	} else {
		cost.Minerals = rules.Minerals{each, each, each}
	}
	return cost
}

func converted(c data.Cost) rules.Cost {
	return rules.Cost{Minerals: rules.Minerals{c.Ironium, c.Boranium, c.Germanium}, Resources: c.Resources}
}

func each(a, b data.Cost, change func(a, b int) int) data.Cost {
	return data.Cost{
		Resources: change(a.Resources, b.Resources), Ironium: change(a.Ironium, b.Ironium),
		Boranium: change(a.Boranium, b.Boranium), Germanium: change(a.Germanium, b.Germanium),
	}
}

// designCost is less for a starbase that replaces another.
func (r reader) designCost(p *store.PlanetEntity, number int) rules.Cost {
	owner := r.player.PlayerNumber
	if number < firstStarbase {
		d, ok := r.store.Design(owner, number)
		if !ok {
			return rules.Cost{}
		}
		return converted(d.Cost(r.player))
	}
	d, ok := r.store.StarbaseDesign(owner, number-firstStarbase)
	if !ok {
		return rules.Cost{}
	}
	cost := d.Cost(r.player)
	if old, ok := r.store.StarbaseDesign(owner, p.StarbaseDesign); ok && p.HasStarbase {
		if old.HullId != d.HullId {
			cost = each(cost, old.Cost(r.player), func(now, before int) int { return max(now/2, now-before/2) })
		} else {
			cost = r.refitCost(cost, old, d)
		}
	}
	if r.player.HasLRT(blocks.LRTImprovedStarbases) || r.player.PRT == blocks.PRTAlternateReality {
		cost = each(cost, cost, func(c, _ int) int { return c - c/5 })
	}
	return converted(each(cost, cost, func(c, _ int) int { return (c + 1) / 2 }))
}

// refitCost is for a starbase of the same hull: the parts that change are paid in part, the others are not.
func (r reader) refitCost(cost data.Cost, before, after *store.DesignEntity) data.Cost {
	race, tech := r.player.Traits(), r.player.Tech
	hull, _ := race.TrueHullCost(before.HullId, tech)
	minus := func(a, b int) int { return a - b }
	cost = each(cost, hull, minus)
	kept := map[int]store.EquippedItem{}
	for _, item := range before.EquippedItems() {
		kept[item.SlotIndex] = item
	}
	for _, item := range after.EquippedItems() {
		was, ok := kept[item.SlotIndex]
		if !ok {
			continue
		}
		oldCost, _ := race.TruePartCost(was.Category, was.ItemID, tech)
		newCost, _ := race.TruePartCost(item.Category, item.ItemID, tech)
		least, credit := 0, 10
		switch {
		case was.Category != item.Category:
			least, credit = 3, 7
		case was.ItemID != item.ItemID:
			least, credit = 2, 8
		}
		saved := each(newCost.Times(item.Count), oldCost.Times(was.Count), func(now, old int) int {
			return now - max(least*now/10, now-credit*old/10)
		})
		cost = each(cost, saved, func(c, s int) int { return max(0, c-s) })
	}
	return cost
}
