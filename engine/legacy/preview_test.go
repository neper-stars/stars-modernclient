package legacy_test

import (
	"encoding/json"
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"github.com/neper-stars/stars-modernclient/engine/game"
	"github.com/neper-stars/stars-modernclient/engine/legacy"
	"github.com/neper-stars/stars-modernclient/engine/rules"
)

// received is a turn as the page has it: only what the JSON says.
func received(t *testing.T, directory string) *game.Turn {
	t.Helper()
	loaded, err := legacy.Load(read(t, directory, "game.xy"), read(t, directory, "game.m1"), nil)
	require.NoError(t, err)
	text, err := json.Marshal(loaded)
	require.NoError(t, err)
	turn := &game.Turn{}
	require.NoError(t, json.Unmarshal(text, turn))
	return turn
}

func items(queue []game.Production) []game.QueueItem {
	list := []game.QueueItem{}
	for _, line := range queue {
		list = append(list, line.QueueItem)
	}
	return list
}

func TestPreviewOfTheSame(t *testing.T) {
	for _, directory := range []string{"map", "packets", "objects"} {
		turn := received(t, directory)
		orders := []game.Order{{Research: &game.Research{Percent: turn.Research.Percent, Current: turn.Research.Current, Next: turn.Research.Next}}}
		for _, p := range turn.Planets {
			if e := p.Economy; e != nil {
				orders = append(orders,
					game.Order{Settings: &game.PlanetSettings{Planet: p.ID, ResearchGetsLeftovers: e.ResearchGetsLeftovers, Route: e.Route, Packets: e.Packets}},
					game.Order{Production: &game.Queue{Planet: p.ID, Items: items(e.Queue)}})
			}
		}
		for _, f := range turn.Fleets {
			if f.Orders == nil {
				continue
			}
			legs := []game.Leg{}
			for _, w := range f.Route {
				legs = append(legs, w.Leg)
			}
			orders = append(orders, game.Order{Route: &game.Route{Fleet: f.Number, Here: f.Orders.Here, Legs: legs, Repeat: f.Orders.Repeat}})
		}
		for _, list := range [][]game.Order{nil, orders} {
			changes, err := rules.Preview(turn, list)
			require.NoError(t, err)
			assert.Empty(t, changes.Planets, directory)
			assert.Empty(t, changes.Fleets, directory)
			assert.Empty(t, changes.Gone, directory)
			assert.Equal(t, turn.Research, changes.Research, directory)
		}
	}
}

func TestPreview(t *testing.T) {
	turn := received(t, "packets")
	before, err := json.Marshal(turn)
	require.NoError(t, err)
	var planet game.Planet
	for _, p := range turn.Planets {
		if p.Economy != nil && len(p.Economy.Queue) > 1 && p.Economy.Queue[0].Percent > 0 {
			planet = p
			break
		}
	}
	require.NotNil(t, planet.Economy)

	// The first line at the end keeps what it got
	queue := planet.Economy.Queue
	moved := append(items(queue[1:]), queue[0].QueueItem)
	changes, err := rules.Preview(turn, []game.Order{{Production: &game.Queue{Planet: planet.ID, Items: moved}}})
	require.NoError(t, err)
	require.Len(t, changes.Planets, 1)
	last := changes.Planets[0].Economy.Queue[len(queue)-1]
	assert.Equal(t, queue[0].Percent, last.Percent)
	assert.Equal(t, queue[0].Name, last.Name)
	assert.Equal(t, queue[0].Cost, last.Cost)

	// Without a queue, all the resources go to research
	changes, err = rules.Preview(turn, []game.Order{
		{Production: &game.Queue{Planet: planet.ID, Items: moved}},
		{Production: &game.Queue{Planet: planet.ID}},
	})
	require.NoError(t, err)
	require.Len(t, changes.Planets, 1)
	assert.Empty(t, changes.Planets[0].Economy.Queue)
	assert.Greater(t, changes.Research.Budget, turn.Research.Budget)

	// Research can take everything
	changes, err = rules.Preview(turn, []game.Order{{Research: &game.Research{Percent: 100, Current: game.Weapons, Next: game.LowestField}}})
	require.NoError(t, err)
	assert.Equal(t, 100, changes.Research.Percent)
	assert.Equal(t, game.Weapons, changes.Research.Current)
	for _, p := range changes.Planets {
		if !p.Economy.ResearchGetsLeftovers {
			assert.Zero(t, p.Economy.Available)
		}
	}

	after, err := json.Marshal(turn)
	require.NoError(t, err)
	assert.JSONEq(t, string(before), string(after), "the turn stays as it is")

	for _, wrong := range []game.Order{
		{},
		{Production: &game.Queue{Planet: 9999}},
		{Settings: &game.PlanetSettings{Planet: 9999}},
		{Production: &game.Queue{Planet: planet.ID, Items: []game.QueueItem{{Product: game.Product{Kind: game.ProductShip, Design: 99}, Count: 1}}}},
		{Production: &game.Queue{Planet: planet.ID, Items: []game.QueueItem{{Product: game.Product{Kind: game.ProductMine}}}}},
	} {
		_, err := rules.Preview(turn, []game.Order{wrong})
		require.ErrorIs(t, err, game.ErrInvalidOrder)
	}
}

// What the player can add must be accepted at the end of the turn.
func TestProductsCompile(t *testing.T) {
	for _, directory := range []string{"map", "packets", "objects"} {
		universe, turn := read(t, directory, "game.xy"), read(t, directory, "game.m1")
		loaded, err := legacy.Load(universe, turn, nil)
		require.NoError(t, err)
		orders := []game.Order{}
		for _, p := range loaded.Planets {
			if p.Economy == nil {
				continue
			}
			queue := []game.QueueItem{}
			for _, product := range p.Economy.Products {
				assert.NotContains(t, product.Name, "Unknown")
				count := product.InLine
				if product.Limit != nil {
					count = min(count, *product.Limit)
				}
				queue = append(queue, game.QueueItem{Product: product.Product, Auto: product.Auto, Count: count})
			}
			orders = append(orders, game.Order{Production: &game.Queue{Planet: p.ID, Items: queue}})
		}
		_, err = legacy.Compile(universe, turn, orders)
		require.NoError(t, err, directory)
		_, err = rules.Preview(loaded, orders)
		require.NoError(t, err, directory)
	}
}
