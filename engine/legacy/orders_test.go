package legacy_test

import (
	"os"
	"path/filepath"
	"slices"
	"testing"

	"github.com/neper-stars/houston/blocks"
	"github.com/neper-stars/houston/parser"
	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"github.com/neper-stars/stars-modernclient/engine/game"
	"github.com/neper-stars/stars-modernclient/engine/legacy"
)

// The effect of the orders is checked with stars-host in tests/host.

// written returns the orders of a file.
func written(t *testing.T, universe, turn []byte, list ...game.Order) []blocks.Block {
	t.Helper()
	file, err := legacy.Compile(universe, turn, list)
	require.NoError(t, err)
	all, err := parser.FileData(file).BlockList()
	require.NoError(t, err)
	return all[2 : len(all)-1] // without the headers and the footer
}

// What the turn says can be ordered again, and changes nothing.
func TestCompileTheSame(t *testing.T) {
	turns, err := filepath.Glob("../../testdata/*/*.m*")
	require.NoError(t, err)
	fleets, started := 0, 0
	for _, name := range turns {
		maps, err := filepath.Glob(filepath.Join(filepath.Dir(name), "*.xy"))
		require.NoError(t, err)
		require.Len(t, maps, 1)
		universe, err := os.ReadFile(maps[0])
		require.NoError(t, err)
		data, err := os.ReadFile(name)
		require.NoError(t, err)
		turn, err := legacy.Load(universe, data, nil)
		require.NoError(t, err)

		var routes, queues []game.Order
		for _, f := range turn.Fleets {
			if f.Owner != turn.Player {
				continue
			}
			route := &game.Route{Fleet: f.Number, Here: f.Orders.Here, Repeat: f.Orders.Repeat}
			for _, w := range f.Route {
				route.Legs = append(route.Legs, w.Leg)
			}
			routes = append(routes, game.Order{Route: route})
			fleets++
		}
		assert.Empty(t, written(t, universe, data, routes...), name)

		for _, p := range turn.Planets {
			if p.Economy == nil {
				continue
			}
			queue := &game.Queue{Planet: p.ID}
			for _, item := range p.Economy.Queue {
				queue.Items = append(queue.Items, item.QueueItem)
			}
			queues = append(queues, game.Order{Production: queue})
		}
		present := map[int][]blocks.QueueItem{}
		planet := -1
		all, err := parser.FileData(data).BlockList()
		require.NoError(t, err)
		for _, b := range all {
			switch o := b.(type) {
			case blocks.PlanetBlock:
				planet = o.PlanetNumber
			case blocks.ProductionQueueBlock:
				present[planet] = o.Items
			}
		}
		for _, b := range written(t, universe, data, queues...) {
			change, ok := b.(blocks.ProductionQueueChangeBlock)
			require.True(t, ok)
			require.Len(t, change.Items, len(present[change.PlanetId]), name)
			for i, item := range change.Items {
				assert.Equal(t, present[change.PlanetId][i], item, "%s, planet %d", name, change.PlanetId)
				if item.CompletePercent > 0 {
					started++
				}
			}
		}
	}
	assert.NotZero(t, fleets)
	assert.NotZero(t, started, "what is partly built")
}

func TestCompileRefuses(t *testing.T) {
	universe, data := read(t, "engine", "game.xy"), read(t, "engine", "game.m1")
	const home, crazy = 14, 11
	space := func(x, y int) game.Target {
		return game.Target{Kind: game.TargetSpace, Point: game.Point{X: x, Y: y}}
	}
	flight := func(leg game.Leg) game.Order {
		return game.Order{Route: &game.Route{Legs: []game.Leg{leg}}}
	}
	product := func(p game.Product, auto bool, count int) game.Order {
		return game.Order{Production: &game.Queue{Planet: home, Items: []game.QueueItem{{Product: p, Auto: auto, Count: count}}}}
	}
	design := func(number int, hull string, slots ...game.Fitting) game.Order {
		return game.Order{Design: &game.DesignChange{DesignID: game.DesignID{Number: number}, Blueprint: game.Blueprint{Name: "New", Hull: hull, Slots: slots}}}
	}
	doing := func(task game.Task) game.Order { return game.Order{Route: &game.Route{Here: &task}} }
	number := func(n int) *int { return &n }
	atHome := game.Target{Kind: game.TargetPlanet, Number: home}
	tests := map[string]game.Order{
		"two orders in one":    {Research: &game.Research{Current: game.Energy, Next: game.SameField}, Merge: &game.Merge{Fleets: []int{1}}},
		"planet of nobody":     {Settings: &game.PlanetSettings{Planet: crazy}},
		"colonies by hand":     {Colonies: &game.Colonies{Items: []game.QueueItem{{Product: game.Product{Kind: game.ProductMine}, Count: 1}}}},
		"no such automatic":    {Colonies: &game.Colonies{Items: []game.QueueItem{{Product: game.Product{Kind: game.ProductScanner}, Auto: true, Count: 1}}}},
		"too many for a line":  {Colonies: &game.Colonies{Items: []game.QueueItem{{Product: game.Product{Kind: game.ProductMine}, Auto: true, Count: 70000}}}},
		"too many lines":       {Colonies: &game.Colonies{Items: slices.Repeat([]game.QueueItem{{Product: game.Product{Kind: game.ProductMine}, Auto: true, Count: 1}}, 13)}},
		"queue of a planet":    {Production: &game.Queue{Planet: crazy}},
		"route to nowhere":     {Settings: &game.PlanetSettings{Planet: home, Route: number(500)}},
		"packets to nowhere":   {Settings: &game.PlanetSettings{Planet: home, Packets: &game.PacketTarget{Planet: 500, Warp: 7}}},
		"slow packets":         {Settings: &game.PlanetSettings{Planet: home, Packets: &game.PacketTarget{Planet: crazy, Warp: 3}}},
		"unknown product":      product(game.Product{Kind: "castle"}, false, 1),
		"never automatic":      product(game.Product{Kind: game.ProductScanner}, true, 1),
		"always automatic":     product(game.Product{Kind: game.ProductMinTerraforming}, false, 1),
		"unknown kind":         product(game.Product{Kind: game.ProductUnknown}, false, 1),
		"no such design":       product(game.Product{Kind: game.ProductShip, Design: 15}, false, 1),
		"none of a product":    product(game.Product{Kind: game.ProductMine}, false, 0),
		"no such fleet":        {Route: &game.Route{Fleet: 99}},
		"outside of the map":   flight(game.Leg{To: space(9000, 1200), Warp: 5}),
		"no target":            flight(game.Leg{Warp: 5}),
		"no such planet":       flight(game.Leg{To: game.Target{Kind: game.TargetPlanet, Number: 500}, Warp: 5}),
		"unseen fleet":         flight(game.Leg{To: game.Target{Kind: game.TargetFleet, Owner: 1, Number: 1}, Warp: 5}),
		"unseen wormhole":      flight(game.Leg{To: game.Target{Kind: game.TargetWormhole, Number: 1}, Warp: 5}),
		"too fast":             flight(game.Leg{To: atHome, Warp: 11}),
		"stargate and warp":    flight(game.Leg{To: atHome, Warp: 5, Stargate: true}),
		"unknown task":         doing(game.Task{Kind: "dance"}),
		"mines for 6 years":    doing(game.Task{Kind: game.TaskLayMines, Years: number(6)}),
		"odd patrol":           doing(game.Task{Kind: game.TaskPatrol, Range: number(60)}),
		"transfer to nobody":   doing(game.Task{Kind: game.TaskTransfer}),
		"transfer to myself":   doing(game.Task{Kind: game.TaskTransfer, Player: number(0)}),
		"unknown cargo":        doing(game.Task{Kind: game.TaskTransport, Transports: []game.Transport{{Cargo: "gold", Action: game.LoadAll}}}),
		"unknown action":       doing(game.Task{Kind: game.TaskTransport, Transports: []game.Transport{{Cargo: "fuel", Action: "drink"}}}),
		"200%":                 doing(game.Task{Kind: game.TaskTransport, Transports: []game.Transport{{Cargo: "fuel", Action: game.FillTo, Amount: 200}}}),
		"name of an old fleet": {Rename: &game.Rename{Fleet: 99, Name: "Ghost"}},
		"no name":              {Rename: &game.Rename{}},
		"far away":             {Transfer: &game.CargoTransfer{With: game.Target{Kind: game.TargetPlanet, Number: crazy}, Load: game.Cargo{Fuel: 1}}},
		"cargo of space":       {Transfer: &game.CargoTransfer{With: space(1200, 1200), Load: game.Cargo{Fuel: 1}}},
		"cargo with itself":    {Transfer: &game.CargoTransfer{With: game.Target{Kind: game.TargetFleet}, Load: game.Cargo{Fuel: 1}}},
		"part of a kT":         {Transfer: &game.CargoTransfer{With: atHome, Load: game.Cargo{Colonists: 150}}},
		"no cargo":             {Transfer: &game.CargoTransfer{With: atHome}},
		"too many ships":       {Ships: &game.ShipTransfer{To: 1, Ships: []game.Moved{{Design: 0, Ships: 100}}}},
		"negative ships":       {Ships: &game.ShipTransfer{To: 1, Ships: []game.Moved{{Design: 0, Ships: -1}}}},
		"no ships":             {Ships: &game.ShipTransfer{To: 1}},
		"merged with itself":   {Merge: &game.Merge{Fleets: []int{0}}},
		"merged twice":         {Merge: &game.Merge{Fleets: []int{1, 1}}},
		"merged with nobody":   {Merge: &game.Merge{}},
		"design in use":        design(0, "Scout", game.Fitting{Part: "Quick Jump 5", Count: 1}, game.Fitting{}, game.Fitting{}),
		"design number 16":     design(16, "Scout", game.Fitting{Part: "Quick Jump 5", Count: 1}, game.Fitting{}, game.Fitting{}),
		"no engine":            design(7, "Scout", game.Fitting{}, game.Fitting{}, game.Fitting{}),
		"no such part":         design(7, "Scout", game.Fitting{Part: "Oar", Count: 1}, game.Fitting{}, game.Fitting{}),
		"future part":          design(7, "Scout", game.Fitting{Part: "Trans-Star 10", Count: 1}, game.Fitting{}, game.Fitting{}),
		"starbase as a ship":   design(7, "Orbital Fort", game.Fitting{}, game.Fitting{}, game.Fitting{}, game.Fitting{}, game.Fitting{}),
		"no such hull":         design(7, "Raft"),
		"deletes nothing":      {DeleteDesign: &game.DesignID{Number: 7}},
		"empty battle plan":    {BattlePlan: &game.BattlePlanChange{ID: 1}},
		"no default plan":      {DeleteBattlePlan: number(0)},
		"no such plan":         {UseBattlePlan: &game.PlanOfFleet{Plan: 5}},
		"plan of no fleet":     {UseBattlePlan: &game.PlanOfFleet{Fleet: 99}},
	}
	for name, order := range tests {
		t.Run(name, func(t *testing.T) {
			_, err := legacy.Compile(universe, data, []game.Order{order})
			assert.ErrorIs(t, err, game.ErrInvalidOrder)
		})
	}

	turn, err := legacy.Load(universe, data, nil)
	require.NoError(t, err)
	split := func(to int) []game.Order {
		return []game.Order{
			{Merge: &game.Merge{Into: 0, Fleets: []int{1, 3}}},
			{Ships: &game.ShipTransfer{From: 0, To: to, Ships: []game.Moved{{Design: turn.Fleets[1].Primary, Ships: 1}}}},
		}
	}
	_, err = legacy.Compile(universe, data, split(1))
	require.NoError(t, err)
	_, err = legacy.Compile(universe, data, split(6))
	assert.ErrorIs(t, err, game.ErrInvalidOrder, "the host would give the number 1")
}

// The host executes any transfer, so the cargo of others must be protected here.
func TestCompileDoesNotSteal(t *testing.T) {
	universe, data := read(t, "battle", "game.xy"), read(t, "battle", "game.m1")
	turn, err := legacy.Load(universe, data, nil)
	require.NoError(t, err)
	owners := map[game.Point]int{}
	planets := map[game.Point]int{}
	for _, p := range turn.Planets {
		if p.Owner != nil && *p.Owner != turn.Player {
			owners[p.Point], planets[p.Point] = *p.Owner, p.ID
		}
	}
	for _, f := range turn.Fleets {
		if _, ok := owners[f.Point]; !ok || f.Owner != turn.Player {
			continue
		}
		transfer := func(ironium, colonists int) game.Order {
			return game.Order{Transfer: &game.CargoTransfer{
				Fleet: f.Number, With: game.Target{Kind: game.TargetPlanet, Number: planets[f.Point]},
				Load: game.Cargo{Minerals: game.Minerals{Ironium: ironium}, Colonists: colonists},
			}}
		}
		_, err := legacy.Compile(universe, data, []game.Order{transfer(5, 0)})
		require.ErrorIs(t, err, game.ErrInvalidOrder)
		_, err = legacy.Compile(universe, data, []game.Order{transfer(-5, -300), transfer(5, 300)})
		require.NoError(t, err, "what was given can be taken back")
		_, err = legacy.Compile(universe, data, []game.Order{transfer(-5, 0), transfer(6, 0)})
		require.ErrorIs(t, err, game.ErrInvalidOrder)
		return
	}
	require.Fail(t, "no fleet at a planet of somebody else")
}

// The host would create what was not thrown away.
func TestCompileJettison(t *testing.T) {
	universe, data := read(t, "map", "game.xy"), read(t, "map", "game.m1")
	turn, err := legacy.Load(universe, data, nil)
	require.NoError(t, err)
	i := slices.IndexFunc(turn.Fleets, func(f game.Fleet) bool { return f.Name == "Medium Freighter #2" })
	require.GreaterOrEqual(t, i, 0)
	f := turn.Fleets[i]
	jettison := func(load game.Cargo) game.Order {
		return game.Order{Transfer: &game.CargoTransfer{Fleet: f.Number, With: game.Target{Kind: game.TargetSpace, Point: f.Point}, Load: load}}
	}
	_, err = legacy.Compile(universe, data, []game.Order{jettison(game.Cargo{Colonists: -500, Fuel: -5}), jettison(game.Cargo{Colonists: 500})})
	require.NoError(t, err)
	for name, orders := range map[string][]game.Order{
		"never thrown": {jettison(game.Cargo{Colonists: 100})},
		"more":         {jettison(game.Cargo{Colonists: -500}), jettison(game.Cargo{Colonists: 600})},
		"fuel":         {jettison(game.Cargo{Fuel: -5}), jettison(game.Cargo{Fuel: 5})},
	} {
		_, err = legacy.Compile(universe, data, orders)
		assert.ErrorIs(t, err, game.ErrInvalidOrder, name)
	}
}
