package rules_test

import (
	"testing"

	"github.com/stretchr/testify/assert"

	"github.com/neper-stars/stars-modernclient/engine/rules"
)

var race = rules.Race{
	Growth: 15, ColonistsPerResource: 10, FactoryOutput: 10, MineOutput: 10, FactoriesOperated: 10, MinesOperated: 10, AlchemyCost: 100,
}

// A planet that does not grow, with 100 resources a year.
func planet(queue ...rules.Item) rules.Planet {
	return rules.Planet{Population: 1000, MaxPopulation: 1000, Value: 100, Minerals: rules.Minerals{10, 10, 10}, Queue: queue}
}

func TestForecast(t *testing.T) {
	ship := func(count, iron, resources int) rules.Item {
		return rules.Item{Count: count, Cost: rules.Cost{Minerals: rules.Minerals{iron}, Resources: resources}}
	}
	alchemy := rules.Item{Kind: rules.Alchemy, Auto: true, Count: 1, Cost: rules.Cost{Resources: 100}}
	for name, tc := range map[string]struct {
		queue []rules.Item
		want  []rules.Schedule
	}{
		"nothing":    {nil, []rules.Schedule{}},
		"one a year": {[]rules.Item{ship(3, 0, 100)}, []rules.Schedule{{First: 1, Last: 3}}},
		// Whole percents are paid, so a little is lost each year: 300 resources need more than 3 years
		"the second waits":        {[]rules.Item{ship(1, 0, 150), ship(1, 0, 150)}, []rules.Schedule{{First: 2, Last: 2}, {First: 4, Last: 4}}},
		"without minerals, never": {[]rules.Item{ship(1, 20, 10)}, []rules.Schedule{{First: rules.Unscheduled, Last: rules.Unscheduled}}},
		"some of them":            {[]rules.Item{ship(2, 10, 10)}, []rules.Schedule{{First: 1, Last: rules.Unscheduled}}},
		"alchemy for the next":    {[]rules.Item{alchemy, ship(1, 12, 0)}, []rules.Schedule{{First: rules.AsNeeded, Last: rules.AsNeeded}, {First: 2, Last: 2}}},
		"nothing to improve":      {[]rules.Item{{Kind: rules.Terraform, Auto: true, Count: 5, Cost: rules.Cost{Resources: 70}}}, []rules.Schedule{{}}},
	} {
		t.Run(name, func(t *testing.T) {
			assert.Equal(t, tc.want, planet(tc.queue...).Forecast(race))
		})
	}

	p := planet(ship(1, 0, 100))
	slow := race
	slow.ResearchPercent = 50
	assert.Equal(t, []rules.Schedule{{First: 2, Last: 2}}, p.Forecast(slow), "research takes its part")
	p.ResearchGetsLeftovers = true
	assert.Equal(t, []rules.Schedule{{First: 1, Last: 1}}, p.Forecast(slow))
}
