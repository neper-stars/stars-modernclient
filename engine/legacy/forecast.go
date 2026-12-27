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

// cost is GetProductionCosts of the original, for what is not a design.
func (r reader) cost(item store.ProductionItem) rules.Cost {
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
