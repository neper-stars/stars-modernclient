package referee

import (
	"os"
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"github.com/neper-stars/stars-modernclient/engine/game"
	"github.com/neper-stars/stars-modernclient/engine/legacy"
)

func example(t *testing.T) *game.Turn {
	t.Helper()
	universe, err := os.ReadFile("../../../../testdata/engine/game.xy")
	require.NoError(t, err)
	file, err := os.ReadFile("../../../../testdata/engine/game.m1")
	require.NoError(t, err)
	turn, err := legacy.Load(universe, file, nil)
	require.NoError(t, err)
	return turn
}

// A host that ignores the orders, and where nothing happens in a year, must not look right.
func TestIgnoredOrders(t *testing.T) {
	before, after := example(t), example(t)
	after.Year++
	home := before.Planets[14]
	require.NotNil(t, home.Economy)
	sniper := 3
	report, err := Compare(before, []game.Order{
		{Research: &game.Research{Percent: 42, Current: game.Weapons, Next: game.Energy}},
		{Production: &game.Queue{Planet: home.ID, Items: []game.QueueItem{{Product: game.Product{Kind: game.ProductMine}, Count: 1}, {Product: game.Product{Kind: game.ProductFactory}, Auto: true, Count: 1}}}},
		{Rename: &game.Rename{Fleet: 4, Name: "Bodyguard"}},
		{Route: &game.Route{Fleet: 1, Legs: []game.Leg{{To: game.Target{Kind: game.TargetSpace, Point: game.Point{X: home.X + 100, Y: home.Y}}, Warp: 5}}}},
		{Transfer: &game.CargoTransfer{Fleet: 3, With: game.Target{Kind: game.TargetPlanet, Number: home.ID}, Load: game.Cargo{Colonists: 1000}}},
		{Design: &game.DesignChange{DesignID: game.DesignID{Number: 9}, Blueprint: game.Blueprint{
			Name: "Eye", Hull: "Scout", Slots: []game.Fitting{{Part: "Quick Jump 5", Count: 1}, {}, {}},
		}}},
		{DeleteDesign: &game.DesignID{Number: 5}},
		{UseBattlePlan: &game.PlanOfFleet{Fleet: 4, Plan: 2}},
		{DeleteBattlePlan: &sniper},
	}, after)
	require.NoError(t, err)
	found := map[string]bool{}
	for _, d := range report.Differences {
		assert.Empty(t, d.Reason, d)
		found[d.Check] = true
	}
	for _, check := range []string{
		"research: percent", "research: field", "planet: queue", "planet: mines", "planet: population", "fleet: name", "fleet: flies", "fleet: route", "cargo: kept",
		"design: exists", "design: deleted", "battle plans", "fleet: battle plan",
	} {
		assert.True(t, found[check], check)
	}
	assert.False(t, found["fleet: ships"])

	_, err = Compare(before, nil, before)
	assert.Error(t, err, "the same year")
}

func TestQueueTrouble(t *testing.T) {
	line := func(kind game.ProductKind, auto bool, count, first, last int) game.Production {
		return game.Production{QueueItem: game.QueueItem{Product: game.Product{Kind: kind}, Auto: auto, Count: count}, Name: string(kind), First: first, Last: last}
	}
	started := line(game.ProductFactory, false, 1, 0, 0)
	started.Percent = 40
	promised := []game.Production{
		line(game.ProductShip, false, 2, 1, 1), line(game.ProductDefense, false, 5, 1, 3), line(game.ProductFactory, true, 10, 1, 9), line(game.ProductMine, true, 3, 2, 9),
	}
	rest := []game.Production{line(game.ProductDefense, false, 3, 0, 0), line(game.ProductFactory, true, 10, 0, 0), line(game.ProductMine, true, 3, 0, 0)}
	assert.Empty(t, queueTrouble(promised, rest))
	assert.Empty(t, queueTrouble(promised, []game.Production{rest[0], started, rest[1], rest[2]}), "a factory is not complete")
	assert.Equal(t, "2 ship in the place of 5 defense", queueTrouble(promised, promised))
	assert.Equal(t, "still 5 defense", queueTrouble(promised, promised[1:]))
	assert.Equal(t, "without 3 mine", queueTrouble(promised, rest[:2]))
	assert.Equal(t, "1 factory too", queueTrouble(promised, append(rest, started)))
}
