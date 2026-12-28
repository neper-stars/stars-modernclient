package rules_test

import (
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"github.com/neper-stars/stars-modernclient/engine/game"
	"github.com/neper-stars/stars-modernclient/engine/rules"
)

const (
	freighter = iota
	scout
	tanker
	jumper
)

func to[T any](v T) *T { return &v }

func at(x int) game.Point { return game.Point{X: x, Y: 1000} }

func toPlanet(id, x int) game.Target {
	return game.Target{Kind: game.TargetPlanet, Number: id, Point: at(x)}
}

// small is a turn with two planets of the player that have stargates, one that nobody owns, one that the player never
// saw, and fleets on the first one.
func small() *game.Turn {
	engine := &game.Engine{Count: 1, Needed: 1, Burns: []int{0, 0, 25, 100, 100, 100, 180, 500, 800, 900, 1080}}
	own := func(id, x int, gate *game.Stargate) game.Planet {
		return game.Planet{
			ID: id, Name: "Own", Point: at(x), Owner: to(0), Reported: to(2400), Population: 100_000, MaxPopulation: 1_000_000, Value: to(100),
			Surface: &game.Minerals{Ironium: 100, Boranium: 100, Germanium: 100}, Concentration: &game.Minerals{Ironium: 50, Boranium: 50, Germanium: 50},
			Installations: &game.Installations{Mines: 10, Factories: 10},
			Economy:       &game.Economy{Starbase: &game.Starbase{Dock: to(0), Gate: gate}, Plan: game.Plan{Queue: []game.Production{}}},
		}
	}
	fleet := func(number, colonists int, ships ...game.Squadron) game.Fleet {
		return game.Fleet{
			Point: at(1000), Number: number, Composition: ships, Orders: &game.Orders{}, Route: []game.Waypoint{},
			Cargo: &game.Cargo{Minerals: game.Minerals{Ironium: 10, Boranium: 5}, Colonists: colonists, Fuel: 200},
		}
	}
	turn := &game.Turn{
		Year: 2400,
		Race: game.Race{TrueGrowth: 15, ColonistsPerResource: 1000, Factories: &game.Installation{Output: 10, Operated: 10}, Mines: &game.Installation{Output: 10, Operated: 10}},
		Designs: []game.Design{
			{ID: freighter, Name: "Hauler", Mass: 50, FuelCapacity: 100, CargoCapacity: 70, Engine: engine},
			{ID: scout, Name: "Eye", Mass: 20, FuelCapacity: 50, Engine: engine},
			{ID: tanker, Name: "Tanker", Mass: 20, FuelCapacity: 500, Tanker: true, Engine: engine},
			{ID: jumper, Name: "Jumper", Mass: 200, FuelCapacity: 500, Jumps: true, Colonizes: true, Engine: engine},
		},
		Planets: []game.Planet{
			own(0, 1000, &game.Stargate{Mass: to(100), Range: to(200)}),
			own(1, 1100, &game.Stargate{Mass: to(100)}),
			{ID: 2, Name: "Empty", Point: at(1050), Reported: to(2400)},
			{ID: 3, Name: "Unknown", Point: at(1060)},
			own(4, 1300, &game.Stargate{Mass: to(100)}),
			own(5, 3000, &game.Stargate{}),
		},
		Fleets: []game.Fleet{
			fleet(0, 2000, game.Squadron{Design: freighter, Name: "Hauler", Ships: 2}),
			fleet(1, 0, game.Squadron{Design: scout, Name: "Eye", Ships: 1}, game.Squadron{Design: tanker, Name: "Tanker", Ships: 1}),
			fleet(3, 0, game.Squadron{Design: jumper, Name: "Jumper", Ships: 1}),
		},
	}
	turn.Fleets[1].Cargo = &game.Cargo{Fuel: 200}
	turn.Fleets[2].Cargo = &game.Cargo{Fuel: 200}
	rules.Forecast(turn)
	return turn
}

func preview(t *testing.T, turn *game.Turn, list ...game.Order) *game.Changes {
	t.Helper()
	changes, err := rules.Preview(turn, list)
	require.NoError(t, err)
	return changes
}

func jump(fleet int, to game.Target) game.Order {
	return game.Order{Route: &game.Route{Fleet: fleet, Legs: []game.Leg{{To: to, Stargate: true}}}}
}

func TestStargates(t *testing.T) {
	turn := small()
	gate := func(fleet int, to game.Target) game.GateTrouble {
		return preview(t, turn, jump(fleet, to)).Fleets[0].Route[0].Gate
	}
	assert.Equal(t, game.GateFine, gate(1, toPlanet(1, 1100)))
	assert.Equal(t, game.GateUnload, gate(0, toPlanet(1, 1100)))
	assert.Equal(t, game.GateDanger, gate(0, toPlanet(4, 1300)), "too far")
	assert.Equal(t, game.GateNever, gate(1, toPlanet(5, 3000)), "much too far")
	assert.Equal(t, game.GateNever, gate(1, toPlanet(2, 1050)), "nobody there")
	assert.Equal(t, game.GateUncertain, gate(1, toPlanet(3, 1060)), "never seen")
	assert.Equal(t, game.GateNever, gate(1, game.Target{Kind: game.TargetSpace, Point: at(1070)}))
	assert.Equal(t, game.GateDanger, gate(3, toPlanet(1, 1100)), "too heavy")

	turn.Race.CargoJumps = true
	assert.Equal(t, game.GateFine, gate(0, toPlanet(1, 1100)))
	assert.Equal(t, to(1), preview(t, turn, jump(0, toPlanet(1, 1100))).Fleets[0].Route[0].Years)

	// Without a stargate where it leaves
	turn.Planets[0].Economy.Starbase.Gate = nil
	assert.Equal(t, game.GateNever, gate(1, toPlanet(1, 1100)))
	assert.Equal(t, game.GateDanger, gate(3, toPlanet(1, 1100)))
}

func TestPlot(t *testing.T) {
	turn := small()
	plot := func(fleet int, to game.Target, task *game.Task, hurry bool) game.Leg {
		route, err := rules.Plot(turn, nil, game.Route{Fleet: fleet, Legs: []game.Leg{{To: to, Task: task}}}, 0, hurry)
		require.NoError(t, err)
		return route.Legs[0]
	}
	space := func(x int) game.Target { return game.Target{Kind: game.TargetSpace, Point: at(x)} }
	assert.True(t, plot(1, toPlanet(1, 1100), nil, false).Stargate)
	assert.False(t, plot(0, toPlanet(1, 1100), nil, false).Stargate, "with cargo")
	assert.Equal(t, 3, plot(1, space(1009), nil, false).Warp, "not faster than needed")
	assert.Equal(t, 5, plot(1, space(1090), nil, false).Warp, "less fuel than 70% of the tanks")
	assert.Greater(t, plot(1, space(1060), nil, true).Warp, 5)
	assert.Greater(t, plot(1, space(1060), &game.Task{Kind: game.TaskScrap}, false).Warp, 5)

	_, err := rules.Plot(turn, nil, game.Route{Fleet: 1}, 0, false)
	require.ErrorIs(t, err, game.ErrInvalidOrder)
}

func TestTransfer(t *testing.T) {
	turn := small()
	home := toPlanet(0, 1000)
	load := func(fleet int, with game.Target, cargo game.Cargo) game.Order {
		return game.Order{Transfer: &game.CargoTransfer{Fleet: fleet, With: with, Load: cargo}}
	}
	changes := preview(t, turn, load(0, home, game.Cargo{Minerals: game.Minerals{Ironium: 5, Boranium: -5}, Colonists: 1000}))
	require.Len(t, changes.Fleets, 1)
	assert.Equal(t, game.Cargo{Minerals: game.Minerals{Ironium: 15}, Colonists: 3000, Fuel: 200}, *changes.Fleets[0].Cargo)
	require.Len(t, changes.Planets, 1)
	assert.Equal(t, game.Minerals{Ironium: 95, Boranium: 105, Germanium: 100}, *changes.Planets[0].Surface)
	assert.Equal(t, 99_000, changes.Planets[0].Population)
	assert.Less(t, changes.Planets[0].Economy.Resources, turn.Planets[0].Economy.Resources)
	assert.Equal(t, 100, turn.Planets[0].Surface.Ironium, "the turn stays as it is")

	other := game.Target{Kind: game.TargetFleet, Number: 0}
	changes = preview(t, turn, load(1, other, game.Cargo{Fuel: 150}))
	require.Len(t, changes.Fleets, 2)
	assert.Equal(t, 50, changes.Fleets[0].Cargo.Fuel)
	assert.Equal(t, 350, changes.Fleets[1].Cargo.Fuel)

	theirs := game.Fleet{Owner: 1, Number: 4, Point: turn.Planets[0].Point}
	turn.Fleets = append(turn.Fleets, theirs)
	visitor := game.Target{Kind: game.TargetFleet, Owner: 1, Number: 4}
	give := func(to game.Target, ironium int) game.Order {
		return game.Order{Gift: &game.Gift{Planet: 0, To: to, Minerals: game.Minerals{Ironium: ironium}}}
	}
	changes = preview(t, turn, give(visitor, 30))
	require.Len(t, changes.Planets, 1)
	assert.Equal(t, 70, changes.Planets[0].Surface.Ironium)
	assert.Empty(t, changes.Fleets, "the player does not see the cargo")
	changes = preview(t, turn, load(0, visitor, game.Cargo{Fuel: -20}))
	require.Len(t, changes.Fleets, 1)
	assert.Equal(t, 180, changes.Fleets[0].Cargo.Fuel)

	for name, wrong := range map[string]game.Order{
		"gift of too much":    give(visitor, 101),
		"gift taken":          give(visitor, -1),
		"gift to itself":      give(other, 1),
		"colonists to others": load(0, visitor, game.Cargo{Colonists: -100}),
		"more than there is":  load(0, home, game.Cargo{Minerals: game.Minerals{Ironium: 101}}),
		"full":                load(0, home, game.Cargo{Minerals: game.Minerals{Ironium: 100, Boranium: 100}}),
		"no hold":             load(1, home, game.Cargo{Minerals: game.Minerals{Ironium: 1}}),
		"more than it has":    load(0, home, game.Cargo{Minerals: game.Minerals{Germanium: -1}}),
		"fuel of a planet":    load(0, home, game.Cargo{Fuel: -1}),
		"far":                 load(0, toPlanet(1, 1100), game.Cargo{Minerals: game.Minerals{Ironium: 1}}),
		"itself":              load(0, other, game.Cargo{Fuel: 1}),
	} {
		_, err := rules.Preview(turn, []game.Order{wrong})
		require.ErrorIs(t, err, game.ErrInvalidOrder, name)
	}
}

func TestShips(t *testing.T) {
	turn := small()
	assert.Equal(t, "Hauler #1", turn.Fleets[0].Name)
	assert.Equal(t, "Eye+ #2", turn.Fleets[1].Name, "a tanker only wins against fewer ships")

	split := game.Order{Ships: &game.ShipTransfer{From: 0, To: 2, Ships: []game.Moved{{Design: freighter, Ships: 1}}}}
	route := game.Order{Route: &game.Route{Fleet: 0, Legs: []game.Leg{{To: toPlanet(1, 1100), Warp: 5}}}}
	changes := preview(t, turn, route, split)
	require.Len(t, changes.Fleets, 2)
	left, moved := changes.Fleets[0], changes.Fleets[1]
	assert.Equal(t, 2, moved.Number)
	assert.Equal(t, "Hauler #3", moved.Name)
	assert.Equal(t, left.Route, moved.Route)
	assert.Equal(t, 1, left.Ships)
	// 17 of the 35 kT leave, and the first cargoes complete what the divisions lose
	assert.Equal(t, game.Cargo{Minerals: game.Minerals{Ironium: 5, Boranium: 3}, Colonists: 900, Fuel: 100}, *moved.Cargo)
	assert.Equal(t, game.Cargo{Minerals: game.Minerals{Ironium: 5, Boranium: 2}, Colonists: 1100, Fuel: 100}, *left.Cargo)

	merge := game.Order{Merge: &game.Merge{Into: 1, Fleets: []int{0, 2}}}
	changes = preview(t, turn, split, merge, game.Order{Rename: &game.Rename{Fleet: 1, Name: "Convoy"}})
	assert.Equal(t, []int{0}, changes.Gone)
	require.Len(t, changes.Fleets, 1)
	assert.Equal(t, "Convoy", changes.Fleets[0].Name)
	assert.Equal(t, 4, changes.Fleets[0].Ships)
	assert.Equal(t, game.Cargo{Minerals: game.Minerals{Ironium: 10, Boranium: 5}, Colonists: 2000, Fuel: 400}, *changes.Fleets[0].Cargo)

	all := game.Order{Ships: &game.ShipTransfer{From: 0, To: 1, Ships: []game.Moved{{Design: freighter, Ships: 2}}}}
	changes = preview(t, turn, all)
	assert.Equal(t, []int{0}, changes.Gone)
	assert.Equal(t, 20, changes.Fleets[0].Cargo.Colonists/100)

	for name, wrong := range map[string]game.Order{
		"too many":  {Ships: &game.ShipTransfer{From: 0, To: 1, Ships: []game.Moved{{Design: freighter, Ships: 3}}}},
		"none":      {Ships: &game.ShipTransfer{From: 0, To: 1}},
		"all alone": {Ships: &game.ShipTransfer{From: 0, To: 2, Ships: []game.Moved{{Design: freighter, Ships: 2}}}},
		"itself":    {Merge: &game.Merge{Into: 0, Fleets: []int{0}}},
		"twice":     {Merge: &game.Merge{Into: 0, Fleets: []int{1, 1}}},
		"nobody":    {Rename: &game.Rename{Fleet: 9, Name: "Ghost"}},
	} {
		_, err := rules.Preview(turn, []game.Order{wrong})
		require.ErrorIs(t, err, game.ErrInvalidOrder, name)
	}
}

func TestTransferInSpace(t *testing.T) {
	turn := small()
	place := at(1500)
	turn.Fleets[0].Point, turn.Fleets[1].Point = place, place
	turn.Packets = []game.Packet{{Point: at(1600), Owner: 1, Number: 7, Minerals: game.Minerals{Ironium: 50}, Capacity: 50}}
	load := func(kind game.TargetKind, place game.Point, owner, number int, cargo game.Cargo) game.Order {
		return game.Order{Transfer: &game.CargoTransfer{Fleet: 0, With: game.Target{Kind: kind, Owner: owner, Number: number, Point: place}, Load: cargo}}
	}
	ironium := func(amount int) game.Cargo { return game.Cargo{Minerals: game.Minerals{Ironium: amount}} }
	jettison := func(cargo game.Cargo) game.Order { return load(game.TargetSpace, place, 0, 0, cargo) }

	changes := preview(t, turn, jettison(game.Cargo{Minerals: game.Minerals{Ironium: -8}, Colonists: -500, Fuel: -50}), jettison(ironium(3)))
	assert.Equal(t, game.Cargo{Minerals: game.Minerals{Ironium: 5, Boranium: 5}, Colonists: 1500, Fuel: 150}, *changes.Fleets[0].Cargo)
	assert.Equal(t, []game.Jettisoned{{Point: place, Cargo: game.Cargo{Minerals: game.Minerals{Ironium: 5}, Colonists: 500, Fuel: 50}}}, changes.Jettisoned)
	assert.Empty(t, turn.Jettisoned, "the turn stays as it is")

	wrong := func(name string, orders ...game.Order) {
		t.Helper()
		_, err := rules.Preview(turn, orders)
		require.ErrorIs(t, err, game.ErrInvalidOrder, name)
	}
	wrong("more than was thrown", jettison(ironium(-3)), jettison(ironium(4)))
	wrong("fuel", jettison(game.Cargo{Fuel: -10}), jettison(game.Cargo{Fuel: 10}))
	wrong("more than it has", jettison(ironium(-11)))
	wrong("somewhere else", load(game.TargetSpace, at(1501), 0, 0, ironium(-1)))
	wrong("a packet far away", load(game.TargetPacket, at(1600), 1, 7, ironium(1)))

	turn.Salvages = []game.Salvage{{Point: place, Owner: 1, Number: 3, Minerals: game.Minerals{Ironium: 25}, Capacity: 30}}
	salvage := func(cargo game.Cargo) game.Order { return load(game.TargetSalvage, place, 1, 3, cargo) }
	changes = preview(t, turn, salvage(ironium(20)), salvage(ironium(-1)))
	assert.Equal(t, 29, changes.Fleets[0].Cargo.Ironium)
	assert.Equal(t, 6, changes.Salvages[0].Minerals.Ironium)
	assert.Equal(t, 25, turn.Salvages[0].Minerals.Ironium, "the turn stays as it is")
	wrong("more than there is", salvage(ironium(26)))
	wrong("more than there is room for", salvage(ironium(-6)))
	wrong("fuel", salvage(game.Cargo{Fuel: -1}))
	wrong("colonists", salvage(game.Cargo{Colonists: -100}))
	wrong("another one", load(game.TargetPacket, place, 1, 3, ironium(1)))
	wrong("there are minerals in space", jettison(ironium(-1)))

	turn.Fleets[0].Point = at(1000)
	wrong("at a planet", load(game.TargetSpace, at(1000), 0, 0, ironium(-1)))
}

// The damaged ships leave first, and the damage is shared as in the original.
func TestDamageOfMovedShips(t *testing.T) {
	turn := small()
	number := turn.Fleets[0].Number
	turn.Fleets[0].Composition = []game.Squadron{{Design: scout, Ships: 10, Damaged: 30, Damage: 100}}
	move := func(from, to, ships int) game.Order {
		return game.Order{Ships: &game.ShipTransfer{From: from, To: to, Ships: []game.Moved{{Design: scout, Ships: ships}}}}
	}
	squadrons := func(changes *game.Changes) map[int]game.Squadron {
		found := map[int]game.Squadron{}
		for _, f := range changes.Fleets {
			found[f.Number] = f.Composition[0]
		}
		return found
	}
	const other = 2
	split := squadrons(preview(t, turn, move(number, other, 2)))
	assert.Equal(t, game.Squadron{Design: scout, Ships: 2, Damaged: 100, Damage: 100}, split[other])
	assert.Equal(t, game.Squadron{Design: scout, Ships: 8, Damaged: 13, Damage: 100}, split[number], "1 of 8, rounded up")

	split = squadrons(preview(t, turn, move(number, other, 5)))
	assert.Equal(t, game.Squadron{Design: scout, Ships: 5, Damaged: 60, Damage: 100}, split[other])
	assert.Equal(t, game.Squadron{Design: scout, Ships: 5}, split[number])

	back := squadrons(preview(t, turn, move(number, other, 5), move(number, other, 1)))
	assert.Equal(t, game.Squadron{Design: scout, Ships: 6, Damaged: 50, Damage: 100}, back[other], "joined by a ship without damage")
}
