// Package host_test gives orders of each kind to stars-host, and reads what became of them in the next turn.
// Skipped unless STARS_HOST is the path of the program, see run.js.
package host_test

import (
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"github.com/neper-stars/stars-modernclient/engine/game"
	"github.com/neper-stars/stars-modernclient/engine/legacy"
	"github.com/neper-stars/stars-modernclient/engine/rules"
)

const (
	me         = 0
	homeworld  = 14
	crazyHorse = 11 // 38 light-years from the homeworld
)

// The fleets of the player at the start, all at the homeworld.
const (
	armedProbe = iota
	scout
	colonyShip
	freighter
	destroyer
	miner
)

type party struct{ dir string }

// newParty starts from a folder of testdata.
func newParty(t *testing.T, folder string) party {
	t.Helper()
	if os.Getenv("STARS_HOST") == "" {
		t.Skip("STARS_HOST is not set")
	}
	p := party{dir: t.TempDir()}
	for _, name := range []string{"game.hst", "game.xy", "game.m1", "game.m2"} {
		data, err := os.ReadFile(filepath.Join("../../testdata", folder, name))
		require.NoError(t, err)
		require.NoError(t, os.WriteFile(filepath.Join(p.dir, name), data, 0o600))
	}
	return p
}

func (p party) read(t *testing.T, name string) []byte {
	t.Helper()
	data, err := os.ReadFile(filepath.Join(p.dir, name))
	require.NoError(t, err)
	return data
}

func (p party) turn(t *testing.T) *game.Turn {
	t.Helper()
	return p.turnOf(t, me)
}

func (p party) turnOf(t *testing.T, player int) *game.Turn {
	t.Helper()
	turn, err := legacy.Load(p.read(t, "game.xy"), p.read(t, fmt.Sprintf("game.m%d", player+1)), nil)
	require.NoError(t, err)
	return turn
}

// give writes the orders of a player, as JSON like the interface does.
func (p party) give(t *testing.T, player int, orders []game.Order) {
	t.Helper()
	text, err := json.Marshal(orders)
	require.NoError(t, err)
	var list []game.Order
	require.NoError(t, json.Unmarshal(text, &list))
	file, err := legacy.Compile(p.read(t, "game.xy"), p.read(t, fmt.Sprintf("game.m%d", player+1)), list)
	require.NoError(t, err)
	require.NoError(t, os.WriteFile(filepath.Join(p.dir, fmt.Sprintf("game.x%d", player+1)), file, 0o600))
}

// play gives orders to the host, and returns the next turn.
func (p party) play(t *testing.T, orders ...game.Order) *game.Turn {
	t.Helper()
	before := p.turn(t)
	p.give(t, me, orders)

	cmd := exec.Command(os.Getenv("STARS_HOST"), "-s1234", "-g1", "game.hst") //nolint:gosec // the program of the tests
	cmd.Dir = p.dir
	out, err := cmd.CombinedOutput()
	var status *exec.ExitError
	require.True(t, errors.As(err, &status) && status.ExitCode() == 1, "the status is 1 when it succeeds: %v %s", err, out)
	after := p.turn(t)
	require.Equal(t, before.Year+1, after.Year)
	return after
}

func planet(t *testing.T, turn *game.Turn, id int) game.Planet {
	t.Helper()
	for _, p := range turn.Planets {
		if p.ID == id {
			return p
		}
	}
	require.Fail(t, "no such planet")
	return game.Planet{}
}

func fleet(turn *game.Turn, number int) *game.Fleet {
	for i, f := range turn.Fleets {
		if f.Owner == turn.Player && f.Number == number {
			return &turn.Fleets[i]
		}
	}
	return nil
}

func legs(f *game.Fleet) []game.Leg {
	list := []game.Leg{}
	for _, w := range f.Route {
		list = append(list, w.Leg)
	}
	return list
}

func to[T any](v T) *T { return &v }

func TestPlanetOrders(t *testing.T) {
	p := newParty(t, "engine")
	queue := []game.QueueItem{
		{Product: game.Product{Kind: game.ProductGenesisDevice}, Count: 1}, // too expensive: blocks the next ones
		{Product: game.Product{Kind: game.ProductShip, Design: 1}, Count: 2},
		{Product: game.Product{Kind: game.ProductMixedPacket}, Count: 3},
		{Product: game.Product{Kind: game.ProductTerraforming}, Count: 4},
		{Product: game.Product{Kind: game.ProductDefense}, Count: 5},
	}
	after := p.play(t,
		game.Order{Research: &game.Research{Percent: 0, Current: game.Weapons, Next: game.Energy}},
		game.Order{Settings: &game.PlanetSettings{Planet: homeworld, ResearchGetsLeftovers: true, Route: to(crazyHorse)}},
		game.Order{Production: &game.Queue{Planet: homeworld, Items: queue}},
	)
	economy := planet(t, after, homeworld).Economy
	require.NotNil(t, economy)
	assert.True(t, economy.ResearchGetsLeftovers)
	assert.Equal(t, to(crazyHorse), economy.Route)
	kept := []game.QueueItem{}
	for _, item := range economy.Queue {
		kept = append(kept, item.QueueItem)
	}
	assert.Equal(t, queue, kept)
	assert.Equal(t, game.Weapons, after.Research.Current)

	now := planet(t, after, homeworld)
	assert.Positive(t, now.Economy.Growth)
	mines := now.Installations.Mines
	after = p.play(t, game.Order{Production: &game.Queue{Planet: homeworld, Items: []game.QueueItem{
		{Product: game.Product{Kind: game.ProductMine}, Auto: true, Count: 2},
	}}})
	home := planet(t, after, homeworld)
	assert.Equal(t, mines+2, home.Installations.Mines)
	assert.Equal(t, now.Population+now.Economy.Growth, home.Population)
	require.Len(t, home.Economy.Queue, 1, "automatic production stays")
	assert.True(t, home.Economy.Queue[0].Auto)
}

func TestRoutes(t *testing.T) {
	p := newParty(t, "engine")
	start := planet(t, p.turn(t), homeworld).Point
	crazy := planet(t, p.turn(t), crazyHorse).Point
	atCrazy := game.Target{Kind: game.TargetPlanet, Number: crazyHorse, Point: crazy}
	far := func(x int) game.Target {
		return game.Target{Kind: game.TargetSpace, Point: game.Point{X: start.X + x, Y: start.Y + 100}}
	}
	transports := []game.Transport{
		{Cargo: "ironium", Action: game.LoadAll}, {Cargo: "colonists", Action: game.SetAmountTo, Amount: 1500}, {Cargo: "fuel", Action: game.FillTo, Amount: 80},
	}
	route := []game.Leg{
		{To: far(10), Warp: 5, Task: &game.Task{Kind: game.TaskLayMines, Years: to(3)}},
		{To: far(20), Warp: 6, Task: &game.Task{Kind: game.TaskLayMines}},
		{To: far(30), Warp: 7, Task: &game.Task{Kind: game.TaskPatrol, Range: to(150), Warp: to(8)}},
		{To: far(40), Warp: 7, Task: &game.Task{Kind: game.TaskPatrol}},
		{To: atCrazy, Stargate: true, Task: &game.Task{Kind: game.TaskTransfer, Player: to(1)}},
		{To: atCrazy, Warp: 9, Task: &game.Task{Kind: game.TaskTransport, Transports: transports}},
		{To: game.Target{Kind: game.TargetFleet, Owner: me, Number: destroyer, Point: start}, Warp: 4, Task: &game.Task{Kind: game.TaskMerge}},
		{To: atCrazy, Warp: 4, Task: &game.Task{Kind: game.TaskRoute}},
		{To: atCrazy, Warp: 4},
	}
	for i := range route {
		if route[i].Task != nil && route[i].Task.Transports == nil {
			route[i].Task.Transports = []game.Transport{} // as they are read
		}
	}
	colonies := game.Colonies{ResearchGetsLeftovers: true, Items: []game.QueueItem{
		{Product: game.Product{Kind: game.ProductFactory}, Auto: true, Count: 10},
		{Product: game.Product{Kind: game.ProductMaxTerraforming}, Auto: true, Count: 1020},
	}}
	orders := []game.Order{
		{Colonies: &colonies},
		{Route: &game.Route{Fleet: scout, Legs: route, Repeat: true}},
		{Route: &game.Route{
			Fleet: colonyShip,
			Here:  &game.Task{Kind: game.TaskTransport, Transports: []game.Transport{{Cargo: "colonists", Action: game.LoadExactly, Amount: 20}}},
			Legs:  []game.Leg{{To: atCrazy, Warp: 7, Task: &game.Task{Kind: game.TaskColonize}}},
		}},
		{Route: &game.Route{Fleet: destroyer, Here: &game.Task{Kind: game.TaskPatrol, Range: to(200), Warp: to(6)}}},
	}
	expected, err := rules.Preview(p.turn(t), orders)
	require.NoError(t, err)
	after := p.play(t, orders...)
	moving := fleet(after, scout)
	require.NotNil(t, moving)
	assert.NotEqual(t, start, moving.Point)
	assert.True(t, moving.Orders.Repeat)
	assert.Equal(t, route, legs(moving))
	assert.Nil(t, fleet(after, colonyShip), "it becomes the colony")
	colony := planet(t, after, crazyHorse)
	assert.Equal(t, to(me), colony.Owner)
	assert.Equal(t, expected.Colonies, after.Colonies)
	assert.Equal(t, colonies, after.Colonies.Colonies)
	require.NotNil(t, colony.Economy)
	assert.True(t, colony.Economy.ResearchGetsLeftovers)
	queue := []game.QueueItem{}
	for _, line := range colony.Economy.Queue {
		queue = append(queue, line.QueueItem)
	}
	assert.Equal(t, colonies.Items, queue, "the new colony starts with the template")
	assert.Equal(t, &game.Task{Kind: game.TaskPatrol, Transports: []game.Transport{}, Range: to(200), Warp: to(6)}, fleet(after, destroyer).Orders.Here)

	// A shorter route, that keeps its first waypoint
	short := []game.Leg{route[0], route[5]}
	after = p.play(t, game.Order{Route: &game.Route{Fleet: scout, Legs: short}}, game.Order{Colonies: &game.Colonies{}})
	assert.Empty(t, after.Colonies.Items)
	moving = fleet(after, scout)
	assert.False(t, moving.Orders.Repeat)
	assert.Equal(t, short, legs(moving))
}

func TestFleetsAtTheSamePlace(t *testing.T) {
	p := newParty(t, "engine")
	before := p.turn(t)
	home := game.Target{Kind: game.TargetPlanet, Number: homeworld}
	probe, mining := fleet(before, armedProbe).Primary, fleet(before, miner).Primary
	list := []game.Order{
		{Rename: &game.Rename{Fleet: destroyer, Name: "Bodyguard"}},
		{Transfer: &game.CargoTransfer{Fleet: freighter, With: home, Load: game.Cargo{Minerals: game.Minerals{Ironium: 7}, Colonists: 3000}}},
		{Transfer: &game.CargoTransfer{
			Fleet: freighter, With: game.Target{Kind: game.TargetFleet, Owner: me, Number: colonyShip}, Load: game.Cargo{Minerals: game.Minerals{Ironium: -2}},
		}},
		{Merge: &game.Merge{Into: armedProbe, Fleets: []int{miner, scout}}},
		// The first free number is the one of the scout, that was merged
		{Ships: &game.ShipTransfer{From: armedProbe, To: scout, Ships: []game.Moved{{Design: mining, Ships: 1}}}},
		{Ships: &game.ShipTransfer{From: armedProbe, To: scout, Ships: []game.Moved{{Design: probe, Ships: 1}}}},
	}
	promised, err := rules.Preview(before, list)
	require.NoError(t, err)
	after := p.play(t, list...)
	assert.Equal(t, []int{miner}, promised.Gone)
	assert.Len(t, promised.Fleets, 5)
	for _, f := range promised.Fleets {
		got := fleet(after, f.Number)
		require.NotNil(t, got, f.Name)
		assert.Equal(t, f.Name, got.Name)
		assert.Equal(t, f.Composition, got.Composition, f.Name)
		assert.Equal(t, f.Cargo.Minerals, got.Cargo.Minerals, f.Name)
		assert.Equal(t, f.Cargo.Colonists, got.Cargo.Colonists, f.Name)
	}
	assert.Equal(t, "Bodyguard", fleet(after, destroyer).Name)
	cargo := fleet(after, freighter).Cargo
	assert.Equal(t, 5, cargo.Ironium)
	assert.Equal(t, 3000, cargo.Colonists)
	assert.Equal(t, 2, fleet(after, colonyShip).Cargo.Ironium)
	assert.Nil(t, fleet(after, miner))
	assert.Equal(t, 1, fleet(after, armedProbe).Ships)
	assert.Equal(t, 2, fleet(after, scout).Ships)
}

// Two fleets meet in space. What the second one cannot hold comes back.
func TestCargoGivenToAnotherPlayer(t *testing.T) {
	const them = 1
	p := newParty(t, "engine")
	mine, theirs := fleet(p.turn(t), freighter), smallestHold(t, p.turnOf(t, them))
	meeting := game.Target{Kind: game.TargetSpace, Point: game.Point{X: (mine.X + theirs.X) / 2, Y: (mine.Y + theirs.Y) / 2}}
	fly := func(fleet int) game.Order {
		return game.Order{Route: &game.Route{Fleet: fleet, Legs: []game.Leg{{To: meeting, Warp: 5}}}}
	}
	arrived := func() bool {
		return fleet(p.turn(t), freighter).Point == meeting.Point && fleet(p.turnOf(t, them), theirs.Number).Point == meeting.Point
	}

	home := game.Target{Kind: game.TargetPlanet, Number: homeworld}
	load := game.Order{Transfer: &game.CargoTransfer{Fleet: freighter, With: home, Load: game.Cargo{Minerals: game.Minerals{Ironium: 100}}}}
	p.give(t, them, []game.Order{fly(theirs.Number)})
	p.play(t, load, fly(freighter))
	for range 30 {
		if arrived() {
			break
		}
		p.give(t, them, nil)
		p.play(t)
	}
	require.True(t, arrived())
	before := fleet(p.turnOf(t, them), theirs.Number)
	hold := before.Orders.CargoCapacity
	require.Less(t, hold, 100)

	with := game.Target{Kind: game.TargetFleet, Owner: them, Number: theirs.Number}
	p.give(t, them, nil)
	after := p.play(t, game.Order{Transfer: &game.CargoTransfer{Fleet: freighter, With: with, Load: game.Cargo{Minerals: game.Minerals{Ironium: -100}, Fuel: -20}}})
	received := fleet(p.turnOf(t, them), theirs.Number).Cargo
	assert.Equal(t, hold, received.Ironium)
	assert.Equal(t, before.Cargo.Fuel+20, received.Fuel)
	assert.Equal(t, 100-hold, fleet(after, freighter).Cargo.Ironium)
}

func TestMineralsOfAPlanetGivenToAnotherPlayer(t *testing.T) {
	const them = 1
	p := newParty(t, "engine")
	theirs := smallestHold(t, p.turnOf(t, them))
	home := planet(t, p.turn(t), homeworld)
	to := game.Target{Kind: game.TargetPlanet, Number: homeworld, Point: home.Point}
	p.give(t, them, []game.Order{{Route: &game.Route{Fleet: theirs.Number, Legs: []game.Leg{{To: to, Warp: 5}}}}})
	turn := p.play(t)
	for range 30 {
		if f := fleet(p.turnOf(t, them), theirs.Number); f == nil || f.Point == home.Point {
			break
		}
		p.give(t, them, nil)
		turn = p.play(t)
	}
	visitor := fleet(p.turnOf(t, them), theirs.Number)
	require.NotNil(t, visitor, "destroyed")
	require.Equal(t, home.Point, visitor.Point)

	hold := visitor.Orders.CargoCapacity
	with := game.Target{Kind: game.TargetFleet, Owner: them, Number: theirs.Number}
	before := planet(t, turn, homeworld)
	left := make([]int, 0, 2)
	files := map[string][]byte{}
	for _, name := range []string{"game.hst", "game.m1", "game.m2"} {
		files[name] = p.read(t, name)
	}
	for _, gift := range [][]game.Order{nil, {{Gift: &game.Gift{Planet: homeworld, To: with, Minerals: game.Minerals{Ironium: hold + 5}}}}} {
		for name, data := range files {
			require.NoError(t, os.WriteFile(filepath.Join(p.dir, name), data, 0o600))
		}
		p.give(t, them, nil)
		left = append(left, planet(t, p.play(t, gift...), homeworld).Surface.Ironium)
	}
	require.Greater(t, before.Surface.Ironium, hold+5)
	assert.Equal(t, hold, fleet(p.turnOf(t, them), theirs.Number).Cargo.Ironium)
	assert.Equal(t, hold, left[0]-left[1], "what the fleet cannot hold stays")
}

// smallestHold is the fleet that can carry the least, but something.
func smallestHold(t *testing.T, turn *game.Turn) game.Fleet {
	t.Helper()
	var found *game.Fleet
	for i, f := range turn.Fleets {
		if f.Owner == turn.Player && f.Orders.CargoCapacity > 0 && (found == nil || f.Orders.CargoCapacity < found.Orders.CargoCapacity) {
			found = &turn.Fleets[i]
		}
	}
	require.NotNil(t, found)
	return *found
}

// Two fleets go to deep space. One is scrapped there, and the other one takes its minerals, then throws some away.
func TestCargoInSpace(t *testing.T) {
	p := newParty(t, "engine")
	home := planet(t, p.turn(t), homeworld)
	place := game.Point{X: home.X + 60, Y: home.Y}
	space := game.Target{Kind: game.TargetSpace, Point: place}
	fly := func(fleet int) game.Order {
		return game.Order{Route: &game.Route{Fleet: fleet, Legs: []game.Leg{{To: space, Warp: 8}}}}
	}
	transfer := func(with game.Target, load game.Cargo) game.Order {
		return game.Order{Transfer: &game.CargoTransfer{Fleet: freighter, With: with, Load: load}}
	}
	turn := p.play(t, transfer(game.Target{Kind: game.TargetPlanet, Number: homeworld}, game.Cargo{Colonists: 3000}), fly(freighter), fly(destroyer))
	require.Equal(t, place, fleet(turn, freighter).Point)
	turn = p.play(t, game.Order{Route: &game.Route{Fleet: destroyer, Here: &game.Task{Kind: game.TaskScrap}, Legs: []game.Leg{}}})
	require.Len(t, turn.Salvages, 1)
	salvage := turn.Salvages[0]
	require.Equal(t, place, salvage.Point)
	require.Greater(t, salvage.Minerals.Ironium, 3)

	check := func(orders ...game.Order) *game.Turn {
		promised, err := rules.Preview(p.turn(t), orders)
		require.NoError(t, err)
		after := p.play(t, orders...)
		require.Len(t, promised.Fleets, 1)
		assert.Equal(t, promised.Fleets[0].Cargo.Minerals, fleet(after, freighter).Cargo.Minerals)
		assert.Equal(t, promised.Fleets[0].Cargo.Colonists, fleet(after, freighter).Cargo.Colonists)
		return after
	}
	from := game.Target{Kind: game.TargetSalvage, Owner: salvage.Owner, Number: salvage.Number}
	turn = check(transfer(from, game.Cargo{Minerals: game.Minerals{Ironium: 3}}))
	assert.Equal(t, 3, fleet(turn, freighter).Cargo.Ironium)
	for range 5 {
		if len(turn.Salvages) == 0 {
			break
		}
		turn = p.play(t) // minerals in space are lost with time
	}
	require.Empty(t, turn.Salvages)
	turn = check(transfer(space, game.Cargo{Minerals: game.Minerals{Ironium: -3}, Colonists: -1000}), transfer(space, game.Cargo{Minerals: game.Minerals{Ironium: 1}}))
	assert.Equal(t, 1, fleet(turn, freighter).Cargo.Ironium)
	assert.Equal(t, 2000, fleet(turn, freighter).Cargo.Colonists)
}
