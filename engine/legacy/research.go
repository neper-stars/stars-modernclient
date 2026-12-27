package legacy

import (
	"strings"

	"github.com/neper-stars/houston/blocks"
	"github.com/neper-stars/houston/data"

	"github.com/neper-stars/stars-modernclient/engine/game"
	"github.com/neper-stars/stars-modernclient/engine/rules"
)

// levels are in the order of fields.
func levels(t data.TechRequirements) []int {
	return []int{t.Energy, t.Weapons, t.Propulsion, t.Construction, t.Electronics, t.Biotech}
}

func (r reader) research() game.ResearchStatus {
	player := r.playerBlock()
	result := game.ResearchStatus{
		Fields: []game.Field{}, Percent: player.ResearchPercentage, LastYear: int(player.ResearchPointsPrevYear),
		Generalized: r.player.HasLRT(blocks.LRTGeneralizedResearch), BleedingEdge: r.player.HasLRT(blocks.LRTBleedingEdgeTechnology),
		Current: fields[min(player.CurrentResearchField, len(fields)-1)],
		Next:    nextFields[min(player.NextResearchField, len(nextFields)-1)],
	}
	race := r.rulesRace()
	for _, p := range r.store.PlanetsByOwner(r.player.PlayerNumber) {
		result.Resources += r.store.CResourcesAtPlanet(p, r.player)
		result.Budget += r.withQueue(p).ResearchSpending(race)
	}

	slow := r.store.HasGameSetting(data.GameSettingSlowTech)
	price, done := player.ResearchCost, player.TechProgress
	prices := []int{price.Energy, price.Weapons, price.Propulsion, price.Construction, price.Electronics, price.Biotech}
	spent := []uint32{done.Energy, done.Weapons, done.Propulsion, done.Construction, done.Electronics, done.Biotech}
	present, all := levels(r.player.Tech), 0
	for _, level := range present {
		all += level
	}
	for i, name := range fields {
		field := game.Field{Name: name, Level: present[i]}
		if cost, ok := rules.NextLevel(present[i], all, rules.Price(prices[i]), slow); ok {
			paid := int(spent[i])
			if slow {
				paid *= 2
			}
			needed := max(0, cost-paid)
			field.Needed = &needed
			if years, ok := rules.ResearchYears(needed, result.Budget, result.Generalized); ok {
				field.Years = &years
			}
		}
		result.Fields = append(result.Fields, field)
	}
	return result
}

// partCategories are in the order of the original. The hulls of starbases come after SlotOrbital.
var partCategories = []struct {
	slot  uint16
	names data.ItemCategory
}{
	{data.SlotEngine, data.CategoryEngine},
	{data.SlotScanner, data.CategoryScanner},
	{data.SlotShield, data.CategoryShield},
	{data.SlotArmor, data.CategoryArmor},
	{data.SlotBeamWeapon, data.CategoryBeamWeapon},
	{data.SlotTorpedo, data.CategoryTorpedo},
	{data.SlotBomb, data.CategoryBomb},
	{data.SlotMining, data.CategoryMiningRobo},
	{data.SlotMineLayer, data.CategoryMineLayer},
	{data.SlotOrbital, data.CategoryOrbital},
	{data.SlotElectrical, data.CategoryElectrical},
	{data.SlotMechanical, data.CategoryMechanical},
}

func (r reader) technologies() []game.Technology {
	race := r.player.Traits()
	list := []game.Technology{}
	add := func(name string, need data.TechRequirements) {
		t := game.Technology{Name: name, Levels: map[game.TechField]int{}}
		for i, level := range levels(need) {
			if level > 0 {
				t.Levels[fields[i]] = level
			}
		}
		list = append(list, t)
	}
	hulls := func(first, end int) {
		for id := first; id < end; id++ {
			if race.CanUseHull(id) {
				hull := data.GetHull(id)
				add(hull.Name, hull.Tech())
			}
		}
	}
	for _, category := range partCategories {
		for id := 1; ; id++ {
			need, exists := data.PartTech(category.slot, id)
			if !exists {
				break
			}
			if race.CanUsePart(category.slot, id) {
				add(data.GetItemName(category.names, id), need)
			}
		}
		if category.slot == data.SlotOrbital {
			hulls(data.HullOrbitalFort, len(data.Hulls))
		}
	}
	for id := data.TerraformTotal3; id <= data.TerraformRadiation15; id++ {
		// Who has the total ones does not need the others
		if race.CanUseTerraformer(id) && (id <= data.TerraformTotal30 || !race.CanUseTerraformer(data.TerraformTotal3)) {
			name := strings.Replace(data.GetTerraformer(id).Name, "+", "±", 1) // as the game writes it
			add(name, data.GetTerraformer(id).Tech)
		}
	}
	hulls(0, data.HullOrbitalFort)
	for id := data.PlanetaryScannerViewer50; id <= data.DefenseGenesisDevice; id++ {
		if !race.CanUsePlanetary(id) {
			continue
		}
		if scanner := data.GetPlanetaryScanner(id); scanner != nil {
			add(scanner.Name, scanner.Tech)
		} else {
			add(data.GetPlanetaryDefense(id).Name, data.GetPlanetaryDefense(id).Tech)
		}
	}
	return list
}
