package rules_test

import (
	"testing"

	"github.com/stretchr/testify/assert"

	"github.com/neper-stars/stars-modernclient/engine/rules"
)

func TestNextLevel(t *testing.T) {
	cost := func(level, all int, price rules.Price, slow bool) int {
		c, ok := rules.NextLevel(level, all, price, slow)
		assert.True(t, ok)
		return c
	}
	assert.Equal(t, 80, cost(0, 3, rules.Normal, false))
	assert.Equal(t, 140, cost(0, 3, rules.Expensive, false))
	assert.Equal(t, 40, cost(0, 3, rules.Cheap, false))
	assert.Equal(t, 160, cost(0, 3, rules.Normal, true))
	assert.Equal(t, 84700, cost(25, 0, rules.Normal, false))
	_, ok := rules.NextLevel(26, 0, rules.Normal, false)
	assert.False(t, ok)
}

func TestResearchYears(t *testing.T) {
	years := func(needed, budget int, generalized bool) int {
		y, ok := rules.ResearchYears(needed, budget, generalized)
		if !ok {
			return -1
		}
		return y
	}
	assert.Equal(t, 1, years(0, 0, false))
	assert.Equal(t, -1, years(10, 0, false))
	assert.Equal(t, 2, years(101, 100, false))
	assert.Equal(t, 3, years(101, 100, true))
}

func TestResearchSpending(t *testing.T) {
	race := rules.Race{ColonistsPerResource: 10, ResearchPercent: 15, AlchemyCost: 100}
	planet := rules.Planet{Population: 1000, MaxPopulation: 10000, Value: 100}
	assert.Equal(t, 100, planet.ResearchSpending(race), "without a queue, all of it")
	planet.Queue = []rules.Item{{Count: 1, Cost: rules.Cost{Resources: 30}}}
	assert.Equal(t, 70, planet.ResearchSpending(race))
	planet.Queue[0].Count = 100
	assert.Equal(t, 15, planet.ResearchSpending(race))
	planet.ResearchGetsLeftovers = true
	assert.Equal(t, 0, planet.ResearchSpending(race))
}
