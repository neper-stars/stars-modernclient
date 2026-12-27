package legacy

import (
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

	prices, spent := r.studies()
	present, all := levels(r.player.Tech), 0
	for _, level := range present {
		all += level
	}
	for i, name := range fields {
		field := game.Field{Name: name, Level: present[i]}
		if cost, ok := rules.NextLevel(present[i], all, prices[i], r.slowTech()); ok {
			needed := max(0, cost-spent[i])
			field.Needed = &needed
			if years, ok := rules.ResearchYears(needed, result.Budget, result.Generalized); ok {
				field.Years = &years
			}
		}
		result.Fields = append(result.Fields, field)
	}
	return result
}

// studies are the price of each field for the race, and what was already spent for its next level.
func (r reader) studies() (prices []rules.Price, spent []int) {
	player := r.playerBlock()
	price, done := player.ResearchCost, player.TechProgress
	for _, p := range []int{price.Energy, price.Weapons, price.Propulsion, price.Construction, price.Electronics, price.Biotech} {
		prices = append(prices, rules.Price(p))
	}
	for _, s := range []uint32{done.Energy, done.Weapons, done.Propulsion, done.Construction, done.Electronics, done.Biotech} {
		if r.slowTech() {
			s *= 2
		}
		spent = append(spent, int(s))
	}
	return prices, spent
}

func (r reader) slowTech() bool { return r.store.HasGameSetting(data.GameSettingSlowTech) }
