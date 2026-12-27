package legacy

import (
	"math"

	"github.com/neper-stars/houston/blocks"
	"github.com/neper-stars/houston/data"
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
	12:                                    "Terraform Environment",
	13:                                    "Genesis Device",
	blocks.ProductionItemPacketIronium:    "Ironium Mineral Packet",
	blocks.ProductionItemPacketBoranium:   "Boranium Mineral Packet",
	blocks.ProductionItemPacketGermanium:  "Germanium Mineral Packet",
	blocks.ProductionItemPacketMixed:      "Mixed Mineral Packet",
	blocks.ProductionItemScanner:          "Planetary Scanner",
}

const (
	// firstScanner is the item of the first model of planetary scanner in a production queue.
	firstScanner = 18
	// firstStarbase is the item of the first design of starbase: those of ships come before.
	firstStarbase = 16
)

func (r reader) economy(p *store.PlanetEntity) *game.Economy {
	e := &game.Economy{
		Resources:             r.store.CResourcesAtPlanet(p, r.player),
		MaxPopulation:         p.MaxPopulation(r.store, r.player),
		MaxMines:              r.maxOperableMines(p),
		MaxFactories:          r.store.CMaxOperableFactories(p, r.player),
		MaxDefenses:           p.MaxOperableDefenses(r.store, r.player),
		ResearchGetsLeftovers: p.NoResearch,
		Route:                 displayed(p.RouteTarget),
		Queue:                 r.queue(p),
	}
	e.Coverage = r.coverage(min(p.Defenses, e.MaxDefenses))
	if p.HasStarbase {
		if d, ok := r.store.StarbaseDesign(p.Owner, p.StarbaseDesign); ok {
			e.StarbaseDesign = d.Name
		}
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
func (r reader) coverage(defenses int) float64 {
	best := 0
	for id := data.DefenseSDI; id <= data.DefenseNeutronShield; id++ {
		if d := data.GetPlanetaryDefense(id); d.Tech.CanBuildWith(r.player.Tech) {
			best = max(best, d.DefenseValue)
		}
	}
	return 1 - math.Pow(1-float64(best)/1000, float64(defenses))
}

func (r reader) queue(p *store.PlanetEntity) []game.Production {
	list := []game.Production{}
	queue, ok := r.store.ProductionQueue(p.PlanetNumber)
	if !ok {
		return list
	}
	for _, item := range queue.Items {
		list = append(list, game.Production{Name: r.production(item), Auto: item.IsAutoItem(), Count: item.Count})
	}
	return list
}

func (r reader) production(item store.ProductionItem) string {
	owner := r.player.PlayerNumber
	if item.IsShipDesign() {
		d, ok := r.store.Design(owner, item.ItemId)
		if item.ItemId >= firstStarbase {
			d, ok = r.store.StarbaseDesign(owner, item.ItemId-firstStarbase)
		}
		if ok {
			return d.Name
		}
		return "Unknown design"
	}
	if name, ok := productions[item.ItemId]; ok {
		return name
	}
	if scanner := data.GetPlanetaryScanner(item.ItemId - firstScanner + data.PlanetaryScannerViewer50); scanner != nil {
		return scanner.Name
	}
	return "Unknown"
}
