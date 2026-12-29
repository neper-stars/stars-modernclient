package legacy

import (
	"github.com/neper-stars/houston/blocks"
	"github.com/neper-stars/houston/data"

	"github.com/neper-stars/stars-modernclient/engine/game"
)

func (r reader) rules(universe []blocks.Block) game.Rules {
	has := r.store.HasGameSetting
	result := game.Rules{
		UniverseSize: int(r.store.UniverseSize), Density: int(r.store.Density), StartingDistance: int(r.store.StartingDistance),
		MaximumMinerals: has(data.GameSettingMaxMinerals), SlowerTechAdvances: has(data.GameSettingSlowTech),
		AcceleratedBBSPlay: has(data.GameSettingAcceleratedBBS), NoRandomEvents: has(data.GameSettingNoRandomEvents),
		ComputerPlayersFormAlliances: has(data.GameSettingComputerAlliances), PublicPlayerScores: has(data.GameSettingPublicScores),
		GalaxyClumping: has(data.GameSettingGalaxyClumping),
	}
	for _, b := range universe {
		planets, ok := b.(blocks.PlanetsBlock)
		if !ok {
			continue
		}
		v := planets.GetVictoryConditions()
		result.OwnsPercentOfPlanets, result.OwnsPercentOfPlanetsValue = v.OwnsPercentPlanetsEnabled, v.OwnsPercentPlanetsValue
		result.AttainTechInFields = v.AttainTechLevelEnabled
		result.AttainTechInFieldsTechValue, result.AttainTechInFieldsFieldsValue = v.AttainTechLevelValue, v.AttainTechInYFields
		result.ExceedScoreOf, result.ExceedScoreOfValue = v.ExceedScoreEnabled, v.ExceedScoreValue
		result.ExceedNextPlayerScoreBy, result.ExceedNextPlayerScoreByValue = v.ExceedSecondPlaceEnabled, v.ExceedSecondPlaceValue
		result.HasProductionCapacityOf, result.HasProductionCapacityOfValue = v.ProductionCapacityEnabled, v.ProductionCapacityValue
		result.OwnsCapitalShips, result.OwnsCapitalShipsValue = v.OwnCapitalShipsEnabled, v.OwnCapitalShipsValue
		result.HaveHighestScoreAfterYears, result.HaveHighestScoreAfterYearsValue = v.HighestScoreYearsEnabled, v.HighestScoreYearsValue
		result.WinnerMustMeet, result.MinYearsBeforeWinner = v.NumCriteriaMetValue, v.MinYearsBeforeWinValue
		break
	}
	return result
}
