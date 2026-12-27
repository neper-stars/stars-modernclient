package legacy

import (
	"github.com/neper-stars/houston/blocks"
	"github.com/neper-stars/houston/data"
	"github.com/neper-stars/houston/race"
	"github.com/neper-stars/houston/store"

	"github.com/neper-stars/stars-modernclient/engine/game"
	"github.com/neper-stars/stars-modernclient/engine/rules"
)

func (r reader) race() game.Race {
	player, hab := r.playerBlock(), r.player.Hab
	result := game.Race{
		Name: player.NameSingular, PluralName: player.NamePlural,
		TerraformsAtOnce: r.player.PRT == blocks.PRTClaimAdjuster,
		AdvantagePoints:  race.CalculatePoints(store.PlayerBlockToRace(&player)),
		Growth:           r.player.GrowthRate,
		Thrifty:          r.player.HasLRT(blocks.LRTImprovedFuelEfficiency),
		CargoJumps:       r.player.PRT == blocks.PRTInterstellarTraveler,
		CargoHides:       r.player.PRT == blocks.PRTSuperStealth,
		LesserTraits:     []game.Trait{},
		ResearchCosts:    map[game.TechField]game.ResearchCost{},
	}
	result.TrueGrowth = result.Growth
	if r.player.PRT == blocks.PRTHyperExpansion {
		result.TrueGrowth *= 2
	}
	if player.SpendLeftoverPoints < len(leftovers) {
		result.LeftoverPoints = leftovers[player.SpendLeftoverPoints]
	}

	var gravity, temperature, radiation *rules.Band
	if !hab.IsGravityImmune() {
		result.Gravity = &game.Range{Low: hab.GravityLow, High: hab.GravityHigh}
		gravity = &rules.Band{Low: hab.GravityLow, High: hab.GravityHigh}
	}
	if !hab.IsTemperatureImmune() {
		result.Temperature = &game.Range{Low: hab.TemperatureLow, High: hab.TemperatureHigh}
		temperature = &rules.Band{Low: hab.TemperatureLow, High: hab.TemperatureHigh}
	}
	if !hab.IsRadiationImmune() {
		result.Radiation = &game.Range{Low: hab.RadiationLow, High: hab.RadiationHigh}
		radiation = &rules.Band{Low: hab.RadiationLow, High: hab.RadiationHigh}
	}
	result.HabitableOdds = rules.HabitableOdds(gravity, temperature, radiation)

	if prt := data.GetPRT(r.player.PRT); prt != nil && r.player.PRT < len(primaryTraits) {
		result.PrimaryTrait = game.Trait{Name: prt.Name, Text: primaryTraits[r.player.PRT]}
	}
	for i, text := range lesserTraits {
		if lrt := data.GetLRT(i); lrt != nil && data.HasLRT(r.player.LRT, i) {
			result.LesserTraits = append(result.LesserTraits, game.Trait{Name: lrt.Name, Text: text})
		}
	}

	made := r.player.Production
	if r.player.PRT == blocks.PRTAlternateReality {
		result.EnergyDivisor = made.ResourcePerColonist
	} else {
		result.ColonistsPerResource = made.ResourcePerColonist * 100
		result.Factories = &game.Installation{Output: made.FactoryProduction, Cost: made.FactoryCost, Operated: made.FactoriesOperate}
		result.Mines = &game.Installation{Output: made.MineProduction, Cost: made.MineCost, Operated: made.MinesOperate}
		result.CheapFactories = player.FactoriesCost1LessGerm
	}

	cost := player.ResearchCost
	for i, c := range []int{cost.Energy, cost.Weapons, cost.Propulsion, cost.Construction, cost.Electronics, cost.Biotech} {
		result.ResearchCosts[fields[i]] = map[int]game.ResearchCost{
			blocks.ResearchCostExpensive: game.CostsExtra, blocks.ResearchCostNormal: game.CostsStandard, blocks.ResearchCostCheap: game.CostsLess,
		}[c]
	}
	if player.ExpensiveTechStartsAt3 {
		result.ExpensiveFieldsStartAt = 3
		if r.player.PRT == blocks.PRTJackOfAllTrades {
			result.ExpensiveFieldsStartAt = 4
		}
	}
	return result
}
