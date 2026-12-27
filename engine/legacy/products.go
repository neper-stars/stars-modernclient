package legacy

import (
	"github.com/neper-stars/houston/blocks"
	"github.com/neper-stars/houston/data"
	"github.com/neper-stars/houston/store"

	"github.com/neper-stars/stars-modernclient/engine/game"
)

const (
	// mostInLine is the most that one line of a queue can have in the dialog of the original.
	mostInLine = 1020
	// slots of the designs of each player.
	shipDesigns, starbaseDesigns = 16, 10
)

// products are what the player can add to the queue of a planet, in the order of the original (InitProduction).
func (r reader) products(p *store.PlanetEntity) []game.Buildable {
	list := []game.Buildable{}
	add := func(item store.ProductionItem, most int) {
		if most <= 0 {
			return
		}
		product, auto := productOf(item.ItemId, item.IsShipDesign())
		line := game.Buildable{Product: product, Auto: auto, Name: r.production(p, item), Cost: r.gameCost(p, item), InLine: mostInLine}
		if auto && product.Kind == game.ProductAlchemy { // as much as needed: a number has no meaning
			line.InLine = 1
		}
		if most != anyNumber {
			line.Limit = &most
		}
		list = append(list, line)
	}
	design := func(id, most int) {
		add(store.ProductionItem{ItemId: id, ItemType: blocks.ProductionItemTypeCustom}, most)
	}
	other := func(id, most int) {
		add(store.ProductionItem{ItemId: id, ItemType: blocks.ProductionItemTypeStandard}, most)
	}

	owner, orbital := r.player.PlayerNumber, r.player.PRT == blocks.PRTAlternateReality
	base, hasBase := r.store.StarbaseDesign(owner, p.StarbaseDesign)
	hasBase = hasBase && p.HasStarbase
	if hasBase {
		dock := base.Hull().CargoCapacity
		for i := range shipDesigns {
			if d, ok := r.store.Design(owner, i); ok && !received(d) && dock > 0 && (dock == anyDock || dock >= d.Mass()) {
				design(i, anyNumber)
			}
		}
	}
	for i := range starbaseDesigns {
		if d, ok := r.store.StarbaseDesign(owner, i); ok && !received(d) && (!hasBase || i != p.StarbaseDesign) {
			design(firstStarbase+i, 1)
		}
	}
	if r.player.Traits().CanUsePlanetary(data.DefenseGenesisDevice) &&
		data.GetPlanetaryDefense(data.DefenseGenesisDevice).Tech.CanBuildWith(r.player.Tech) {
		other(genesisDevice, 1)
	}
	if r.safeWarp(p) > 0 {
		for _, id := range []int{blocks.ProductionItemPacketIronium, blocks.ProductionItemPacketBoranium, blocks.ProductionItemPacketGermanium, blocks.ProductionItemPacketMixed} {
			other(id, anyNumber)
		}
	}
	if !orbital {
		other(blocks.ProductionItemFactory, p.MaxFactories(r.store, r.player)-p.Factories)
		other(blocks.ProductionItemMine, p.MaxMines(r.store, r.player)-p.Mines)
		other(blocks.ProductionItemDefense, p.MaxDefenses(r.store, r.player)-p.Defenses)
	}
	other(blocks.ProductionItemMineralAlchemy, anyNumber)
	if !orbital && !p.HasScanner() {
		other(blocks.ProductionItemScanner, 1)
	}
	other(terraformEnvironment, terraformable(p.Environment(), p.TerraformedEnvironment(r.player)))
	for id := blocks.ProductionItemAutoMines; id <= blocks.ProductionItemAutoPackets; id++ {
		switch kind := productKinds[id]; {
		case orbital && (kind == game.ProductMine || kind == game.ProductFactory || kind == game.ProductDefense),
			r.player.PRT == blocks.PRTClaimAdjuster && (kind == game.ProductMinTerraforming || kind == game.ProductMaxTerraforming):
		default:
			other(id, anyNumber)
		}
	}
	return list
}

// anyNumber is for products that only have the limit of a line.
const anyNumber = 1 << 20

// received is true for the designs of ships that another player gave.
func received(d *store.DesignEntity) bool {
	for _, b := range d.RawBlocks() {
		if block, ok := b.(blocks.DesignBlock); ok && block.IsTransferred {
			return true
		}
	}
	return false
}

func terraformable(now, best store.Environment) int {
	return distance(now.Gravity, best.Gravity) + distance(now.Temperature, best.Temperature) + distance(now.Radiation, best.Radiation)
}

func distance(a, b int) int { return max(a-b, b-a) }

func (r reader) gameCost(p *store.PlanetEntity, item store.ProductionItem) game.Cost {
	cost := r.cost(p, item)
	return game.Cost{
		Minerals:  game.Minerals{Ironium: cost.Minerals[0], Boranium: cost.Minerals[1], Germanium: cost.Minerals[2]},
		Resources: cost.Resources,
	}
}

// orbitingMines are those of the fleets that mine the planet of an Alternate Reality race.
func (r reader) orbitingMines(p *store.PlanetEntity) []int {
	mines := []int{}
	for _, f := range r.store.FleetsByOwner(p.Owner) {
		// A fleet that has another destination does not count
		if f.X == p.X && f.Y == p.Y && len(f.Waypoints) == 1 && remoteMining(f) {
			mines = append(mines, r.robots(f))
		}
	}
	return mines
}
