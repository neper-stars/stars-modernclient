package legacy

import (
	"math"

	"github.com/neper-stars/houston/blocks"
	"github.com/neper-stars/houston/data"
	"github.com/neper-stars/houston/orders"
	"github.com/neper-stars/houston/store"

	"github.com/neper-stars/stars-modernclient/engine/game"
)

// productions are the names that the original gives to what is not a design (strings.txt). Automatic production
// has other names there, but is marked by game.Production.Auto here.
var productions = map[int]string{
	blocks.ProductionItemAutoMines:        "Mines",
	blocks.ProductionItemAutoFactories:    "Factories",
	blocks.ProductionItemAutoDefenses:     "Defenses",
	blocks.ProductionItemAutoAlchemy:      "Alchemy",
	blocks.ProductionItemAutoMinTerraform: "Min Terraform",
	blocks.ProductionItemAutoMaxTerraform: "Max Terraform",
	blocks.ProductionItemAutoPackets:      "Mineral Packets",
	blocks.ProductionItemFactory:          "Factory",
	blocks.ProductionItemMine:             "Mine",
	blocks.ProductionItemDefense:          "Defenses",
	blocks.ProductionItemMineralAlchemy:   "Mineral Alchemy",
	terraformEnvironment:                  "Terraform Environment",
	genesisDevice:                         "Genesis Device",
	blocks.ProductionItemPacketIronium:    "Ironium Mineral Packet",
	blocks.ProductionItemPacketBoranium:   "Boranium Mineral Packet",
	blocks.ProductionItemPacketGermanium:  "Germanium Mineral Packet",
	blocks.ProductionItemPacketMixed:      "Mixed Mineral Packet",
	blocks.ProductionItemScanner:          "Planetary Scanner",
}

const (
	// firstScanner is the item of the first model of planetary scanner in a production queue.
	firstScanner = 18
	// terraformEnvironment and genesisDevice are the items that houston does not name.
	terraformEnvironment = 12
	genesisDevice        = 13
	// firstStarbase is the item of the first design of starbase: those of ships come before.
	firstStarbase = 16
)

// economy is completed by rules.Forecast.
func (r reader) economy(p *store.PlanetEntity) *game.Economy {
	e := &game.Economy{
		Orbital:       r.player.PRT == blocks.PRTAlternateReality,
		MaxPopulation: p.MaxPopulation(r.store, r.player),
		MaxDefenses:   p.MaxOperableDefenses(r.store, r.player),
		Products:      r.products(p),
		Fractions: game.Fractions{
			Population:    p.DeltaPop,
			Concentration: game.Minerals{Ironium: p.IroniumFraction, Boranium: p.BoraniumFraction, Germanium: p.GermaniumFraction},
		},
		Plan: game.Plan{ResearchGetsLeftovers: p.NoResearch, Route: displayed(p.RouteTarget), Queue: r.queue(p)},
	}
	best := r.bestDefense()
	if p.Defenses > 0 && best != nil {
		e.Coverage = coverage(best, min(p.Defenses, e.MaxDefenses))
		e.DefenseType = best.Name
	}
	e.Scanner = r.planetScanner(p)
	if p.HasStarbase {
		e.Starbase = r.starbase(p)
		if to := displayed(p.MassDriverDest); to != nil {
			e.Packets = &game.PacketTarget{Planet: *to, Warp: p.MassDriverWarp}
		}
	}
	return e
}

// displayed converts the number of a planet as displayed, 0 for none, to its ID.
func displayed(number int) *int {
	if number == 0 {
		return nil
	}
	id := number - 1
	return &id
}

// coverage is what the defenses that work stop, as CalcPctSurvive in produce.c of the original.
func coverage(model *data.PlanetaryDefense, defenses int) float64 {
	return 1 - math.Pow(1-float64(model.DefenseValue)/1000, float64(defenses))
}

// bestDefense is the model of all the defenses of the player, nil when no technology allows any.
func (r reader) bestDefense() *data.PlanetaryDefense {
	var best *data.PlanetaryDefense
	for id := data.DefenseSDI; id <= data.DefenseNeutronShield; id++ {
		if d := data.GetPlanetaryDefense(id); d.Tech.CanBuildWith(r.player.Tech) && (best == nil || d.DefenseValue > best.DefenseValue) {
			best = d
		}
	}
	return best
}

func (r reader) planetScanner(p *store.PlanetEntity) *game.PlanetScanner {
	scanner := &game.PlanetScanner{}
	scanner.Normal, scanner.Penetrating = p.GetScannerRanges(r.store)
	switch {
	case r.player.PRT == blocks.PRTAlternateReality:
		scanner.Name = "Organic"
	case !p.HasScanner():
		return nil
	default:
		best, _ := data.GetBestPlanetaryScanner(r.player.Tech)
		if r.player.HasLRT(blocks.LRTNoAdvancedScanners) {
			best, _ = data.GetBestNormalPlanetaryScanner(r.player.Tech)
		}
		scanner.Name = best.Name
	}
	return scanner
}

const (
	// anyDock is the capacity of the docks that build ships of any mass.
	anyDock = 65535
	// damageUnits is how the files count the damage of a starbase, for one percent.
	damageUnits = 5
)

func (r reader) starbase(p *store.PlanetEntity) *game.Starbase {
	d, ok := r.store.StarbaseDesign(p.Owner, p.StarbaseDesign)
	if !ok {
		return nil
	}
	s := &game.Starbase{Armor: d.ArmorFor(r.player), Shields: d.ShieldsFor(r.player)}
	if dock := d.Hull().CargoCapacity; dock != anyDock {
		s.Dock = &dock
	}
	if p.StarbaseDamage > 0 {
		s.Damage = max(p.StarbaseDamage, damageUnits) / damageUnits
	}
	s.Driver, s.Drivers = d.MassDriver()
	s.Gate = stargate(d)
	return s
}

// stargate is the first one of a starbase, nil without any.
func stargate(d *store.DesignEntity) *game.Stargate {
	limit := func(value int) *int {
		if value < 0 {
			return nil
		}
		return &value
	}
	for _, item := range d.ItemsByCategory(blocks.ItemCategoryOrbital) {
		if gate := data.GetOrbital(item.ItemID); gate != nil && gate.IsStargate {
			return &game.Stargate{Mass: limit(gate.MassLimit), Range: limit(gate.RangeLimit)}
		}
	}
	return nil
}

func (r reader) queue(p *store.PlanetEntity) []game.Production {
	list := []game.Production{}
	queue, ok := r.store.ProductionQueue(p.PlanetNumber)
	if !ok {
		return list
	}
	for _, item := range queue.Items {
		product, auto := productOf(item.ItemId, item.IsShipDesign())
		list = append(list, game.Production{
			QueueItem: game.QueueItem{Product: product, Auto: auto, Count: item.Count},
			Name:      r.production(p, item), Cost: r.gameCost(p, item), Percent: item.CompletePercent,
		})
	}
	return list
}

// colonies reads the default template of production.
func (r reader) colonies() game.ColoniesPlan {
	template := r.playerBlock().ZipProdDefault
	plan := game.ColoniesPlan{Colonies: game.Colonies{ResearchGetsLeftovers: template.NoResearch, Items: []game.QueueItem{}}, MostItems: orders.MaxTemplateItems}
	for _, item := range template.Items {
		product, auto := productOf(int(item.ItemType), false)
		plan.Items = append(plan.Items, game.QueueItem{Product: product, Auto: auto, Count: int(item.Quantity)})
	}
	return plan
}

// productKinds has the products that are not designs, by item of a queue. Those before the automatic limit are automatic.
var productKinds = map[int]game.ProductKind{
	blocks.ProductionItemAutoMines:        game.ProductMine,
	blocks.ProductionItemAutoFactories:    game.ProductFactory,
	blocks.ProductionItemAutoDefenses:     game.ProductDefense,
	blocks.ProductionItemAutoAlchemy:      game.ProductAlchemy,
	blocks.ProductionItemAutoMinTerraform: game.ProductMinTerraforming,
	blocks.ProductionItemAutoMaxTerraform: game.ProductMaxTerraforming,
	blocks.ProductionItemAutoPackets:      game.ProductMixedPacket,
	blocks.ProductionItemFactory:          game.ProductFactory,
	blocks.ProductionItemMine:             game.ProductMine,
	blocks.ProductionItemDefense:          game.ProductDefense,
	blocks.ProductionItemMineralAlchemy:   game.ProductAlchemy,
	terraformEnvironment:                  game.ProductTerraforming,
	genesisDevice:                         game.ProductGenesisDevice,
	blocks.ProductionItemPacketIronium:    game.ProductIronium,
	blocks.ProductionItemPacketBoranium:   game.ProductBoranium,
	blocks.ProductionItemPacketGermanium:  game.ProductGermanium,
	blocks.ProductionItemPacketMixed:      game.ProductMixedPacket,
}

// productOf tells what an item of a queue is, and whether it is automatic.
func productOf(id int, design bool) (product game.Product, auto bool) {
	if design {
		if id >= firstStarbase {
			return game.Product{Kind: game.ProductStarbase, Design: id - firstStarbase}, false
		}
		return game.Product{Kind: game.ProductShip, Design: id}, false
	}
	if kind, ok := productKinds[id]; ok {
		return game.Product{Kind: kind}, id <= blocks.ProductionItemAutoPackets
	}
	if id >= firstScanner && id <= blocks.ProductionItemScanner {
		return game.Product{Kind: game.ProductScanner}, false
	}
	return game.Product{Kind: game.ProductUnknown}, false
}

func (r reader) production(p *store.PlanetEntity, item store.ProductionItem) string {
	owner := r.player.PlayerNumber
	if item.IsShipDesign() {
		d, ok := r.store.Design(owner, item.ItemId)
		if item.ItemId >= firstStarbase {
			d, ok = r.store.StarbaseDesign(owner, item.ItemId-firstStarbase)
		}
		if !ok {
			return "Unknown design"
		}
		if present, exists := r.store.StarbaseDesign(owner, p.StarbaseDesign); item.ItemId >= firstStarbase && p.HasStarbase && exists {
			switch {
			case d.HullId < present.HullId:
				return d.Name + " (downgrade)"
			case d.HullId > present.HullId:
				return d.Name + " (upgrade)"
			}
		}
		return d.Name
	}
	if name, ok := productions[item.ItemId]; ok {
		return name
	}
	if scanner := data.GetPlanetaryScanner(item.ItemId - firstScanner + data.PlanetaryScannerViewer50); scanner != nil {
		return scanner.Name
	}
	return "Unknown"
}
