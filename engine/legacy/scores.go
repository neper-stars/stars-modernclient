package legacy

import (
	"cmp"
	"slices"

	"github.com/neper-stars/houston/blocks"
	"github.com/neper-stars/houston/data"

	"github.com/neper-stars/stars-modernclient/engine/game"
)

// conditionNames are in the order of the original.
var conditionNames = []struct {
	met  data.VictoryCondition
	kind game.ConditionKind
}{
	{data.VictoryOwnsPercentPlanets, game.OwnPlanets},
	{data.VictoryAttainsPercentTechLevels, game.AttainTech},
	{data.VictoryExceedScoreCondition, game.ExceedScore},
	{data.VictoryExceedSecondPlace, game.ExceedSecond},
	{data.VictoryProductionCapacity, game.HaveProduction},
	{data.VictoryOwnCapitalShips, game.OwnCapitalShips},
	{data.VictoryHighestScoreYears, game.HighestScore},
}

// yearScore is a score, and the year that it is about.
type yearScore struct {
	blocks.PlayerScoresBlock
	year int
}

// scoresIn finds the scores of a file. Only those of a history file tell their year.
func scoresIn(list []blocks.Block, turn int) []yearScore {
	scores := []yearScore{}
	for _, b := range list {
		if s, ok := b.(blocks.PlayerScoresBlock); ok {
			year := firstYear + turn
			if s.History {
				year = firstYear + s.Turn
			}
			scores = append(scores, yearScore{s, year})
		}
	}
	return scores
}

// scoresReport gives the scores of all the years that the player knows: the original only writes in the files
// those that the player may see.
func (r reader) scoresReport() []game.Score {
	list := []game.Score{}
	for _, s := range slices.Concat(r.history.scores, r.scores) {
		score := game.Score{
			Player: s.PlayerID, Year: s.year, Score: s.Score, Resources: int(s.Resources), Planets: s.Planets, Starbases: s.Starbases,
			UnarmedShips: s.UnarmedShips, EscortShips: s.EscortShips, CapitalShips: s.CapitalShips, TechLevels: s.TechLevels,
			Met: []game.ConditionKind{}, Winner: s.Winner,
		}
		if !s.History {
			score.Rank = &s.Rank
		}
		for _, c := range conditionNames {
			if s.ConditionsMet&c.met != 0 {
				score.Met = append(score.Met, c.kind)
			}
		}
		same := func(old game.Score) bool { return old.Player == score.Player && old.Year == score.Year }
		if i := slices.IndexFunc(list, same); i >= 0 {
			list[i] = score // the turn says more than the history
		} else {
			list = append(list, score)
		}
	}
	slices.SortFunc(list, func(a, b game.Score) int {
		return cmp.Or(cmp.Compare(a.Player, b.Player), cmp.Compare(a.Year, b.Year))
	})
	return list
}

func victory(universe []blocks.Block) game.Victory {
	result := game.Victory{Conditions: []game.Condition{}}
	for _, b := range universe {
		planets, ok := b.(blocks.PlanetsBlock)
		if !ok {
			continue
		}
		v := planets.GetVictoryConditions()
		result.Needed, result.Years = v.NumCriteriaMetValue, v.MinYearsBeforeWinValue
		result.Conditions = []game.Condition{
			{Kind: game.OwnPlanets, Chosen: v.OwnsPercentPlanetsEnabled, Value: v.OwnsPercentPlanetsValue * planets.GetPlanetCount() / 100},
			{Kind: game.AttainTech, Chosen: v.AttainTechLevelEnabled, Value: v.AttainTechLevelValue, Fields: v.AttainTechInYFields},
			{Kind: game.ExceedScore, Chosen: v.ExceedScoreEnabled, Value: v.ExceedScoreValue},
			{Kind: game.ExceedSecond, Chosen: v.ExceedSecondPlaceEnabled, Value: v.ExceedSecondPlaceValue},
			{Kind: game.HaveProduction, Chosen: v.ProductionCapacityEnabled, Value: v.ProductionCapacityValue},
			{Kind: game.OwnCapitalShips, Chosen: v.OwnCapitalShipsEnabled, Value: v.OwnCapitalShipsValue},
			{Kind: game.HighestScore, Chosen: v.HighestScoreYearsEnabled, Value: v.HighestScoreYearsValue},
		}
		break
	}
	return result
}
