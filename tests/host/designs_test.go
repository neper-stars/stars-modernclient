package host_test

import (
	"slices"
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"github.com/neper-stars/stars-modernclient/engine/game"
	"github.com/neper-stars/stars-modernclient/engine/rules"
)

func parts(list ...game.Fitting) []game.Fitting { return list }

func of(count int, part string) game.Fitting { return game.Fitting{Part: part, Count: count} }

func designOrder(starbase bool, number int, name, hull string, slots []game.Fitting) game.Order {
	return game.Order{Design: &game.DesignChange{
		DesignID: game.DesignID{Starbase: starbase, Number: number}, Blueprint: game.Blueprint{Name: name, Hull: hull, Picture: 3, Slots: slots},
	}}
}

func deletion(starbase bool, number int) game.Order {
	return game.Order{DeleteDesign: &game.DesignID{Starbase: starbase, Number: number}}
}

func build(list ...game.QueueItem) game.Order {
	return game.Order{Production: &game.Queue{Planet: homeworld, Items: list}}
}

func item(kind game.ProductKind, design, count int) game.QueueItem {
	return game.QueueItem{Product: game.Product{Kind: kind, Design: design}, Count: count}
}

var noResearch = game.Order{Research: &game.Research{Percent: 0, Current: game.Energy, Next: game.SameField}}

func designIn(t *testing.T, list []game.Design, id int) game.Design {
	t.Helper()
	i := slices.IndexFunc(list, func(d game.Design) bool { return d.ID == id })
	require.GreaterOrEqual(t, i, 0, "design %d", id)
	return list[i]
}

// playAsShown compares the designs of the next turn, and the fleets that are lost, with the preview.
func playAsShown(t *testing.T, p party, orders ...game.Order) (shown *game.Changes, after *game.Turn) {
	t.Helper()
	shown, err := rules.Preview(p.turn(t), orders)
	require.NoError(t, err)
	after = p.play(t, orders...)
	for _, lists := range [][2][]game.Design{{shown.Designs, after.Designs}, {shown.StarbaseDesigns, after.StarbaseDesigns}} {
		require.Len(t, lists[1], len(lists[0]))
		for i, d := range lists[0] {
			d.Existing, d.Built = lists[1][i].Existing, lists[1][i].Built
			assert.Equal(t, d, lists[1][i])
		}
	}
	for _, number := range shown.Gone {
		assert.Nil(t, fleet(after, number))
	}
	return shown, after
}

var raider = parts(of(1, "Long Hump 6"), of(1, "X-Ray Laser"), of(1, "Laser"), game.Fitting{}, of(2, "Tritanium"), of(1, "Maneuvering Jet"), of(1, "Battle Computer"))

// queueAt is the queue of the homeworld.
func queueAt(t *testing.T, turn *game.Turn) []game.Production {
	t.Helper()
	economy := planet(t, turn, homeworld).Economy
	require.NotNil(t, economy)
	return economy.Queue
}

// playUntilEmpty waits for what the homeworld builds.
func playUntilEmpty(t *testing.T, p party) *game.Turn {
	t.Helper()
	turn := p.turn(t)
	for year := 0; len(queueAt(t, turn)) > 0; year++ {
		require.Less(t, year, 15, "still building")
		turn = p.play(t)
	}
	return turn
}

func TestShipDesigns(t *testing.T) {
	const made, spare = 6, 15
	p := newParty(t, "engine")
	_, after := playAsShown(t, p, noResearch,
		designOrder(false, made, "Raider", "Destroyer", raider),
		designOrder(false, spare, "Spare", "Scout", parts(of(1, "Quick Jump 5"), game.Fitting{}, game.Fitting{})),
		build(item(game.ProductShip, made, 1), item(game.ProductShip, spare, 1)),
	)
	assert.Equal(t, raider, designIn(t, after.Designs, made).Slots)
	queue := queueAt(t, after)
	require.Len(t, queue, 2, "too expensive for a year")
	done := queue[0].Percent
	require.Positive(t, done)

	// Changed when it is partly built: the work is lost, even when the same queue is ordered again
	slower := slices.Clone(raider)
	slower[5] = game.Fitting{}
	shown, after := playAsShown(t, p,
		designOrder(false, made, "Raider II", "Destroyer", slower),
		designOrder(false, spare, "Mule", "Small Freighter", parts(of(1, "Long Hump 6"), of(1, "Cargo Pod"), of(1, "Tritanium"))),
		build(item(game.ProductShip, made, 1), item(game.ProductShip, spare, 1)),
	)
	require.Len(t, shown.Planets, 1)
	assert.Equal(t, "Raider II", shown.Planets[0].Economy.Queue[0].Name)
	assert.Zero(t, shown.Planets[0].Economy.Queue[0].Percent)
	assert.Less(t, queueAt(t, after)[0].Percent, done*3/2, "the work of a year, not of two")

	after = playUntilEmpty(t, p)
	for id, hull := range map[int]string{made: "Destroyer", spare: "Small Freighter"} {
		d := designIn(t, after.Designs, id)
		assert.Equal(t, hull, d.Hull)
		assert.Equal(t, 1, d.Existing)
		assert.Equal(t, 1, d.Built)
		assert.True(t, slices.ContainsFunc(after.Fleets, func(f game.Fleet) bool {
			return f.Owner == me && len(f.Composition) == 1 && f.Composition[0].Design == id
		}))
	}
}

func TestDeletedShips(t *testing.T) {
	p := newParty(t, "engine")
	home := game.Target{Kind: game.TargetPlanet, Number: homeworld, Point: planet(t, p.turn(t), homeworld).Point}
	shown, after := playAsShown(t, p, noResearch,
		game.Order{Merge: &game.Merge{Into: freighter, Fleets: []int{scout, colonyShip}}},
		game.Order{Transfer: &game.CargoTransfer{Fleet: freighter, With: home, Load: game.Cargo{
			Minerals: game.Minerals{Ironium: 101, Boranium: 33, Germanium: 40}, Colonists: 1700, Fuel: 0,
		}}},
		build(item(game.ProductShip, colonyShip, 3)),
		deletion(false, colonyShip),
		deletion(false, destroyer),
	)
	assert.Equal(t, []int{scout, colonyShip, destroyer}, shown.Gone)
	assert.Empty(t, planet(t, after, homeworld).Economy.Queue)
	i := slices.IndexFunc(shown.Fleets, func(f game.Fleet) bool { return f.Number == freighter })
	require.GreaterOrEqual(t, i, 0)
	left := fleet(after, freighter)
	require.NotNil(t, left)
	assert.Equal(t, shown.Fleets[i].Composition, left.Composition)
	assert.Equal(t, shown.Fleets[i].Cargo.Minerals, left.Cargo.Minerals)
	assert.Equal(t, shown.Fleets[i].Cargo.Colonists, left.Cargo.Colonists)
	assert.Less(t, left.Cargo.Ironium, 101, "some went with the colony ship")
}

func TestStarbaseDesigns(t *testing.T) {
	const present, better, fort = 0, 1, 9
	empty := game.Fitting{}
	station := parts(empty, of(8, "X-Ray Laser"), of(8, "Cow-hide Shield"), of(8, "Laser"), of(8, "Cow-hide Shield"), of(8, "Mole-skin Shield"),
		of(1, "Battle Computer"), of(8, "Laser"), empty, of(8, "Alpha Torpedo"), empty, empty)
	p := newParty(t, "engine")

	// Without its starbase, the planet only keeps the queue for the next one and for itself
	shown, after := playAsShown(t, p, noResearch,
		designOrder(true, better, "Bastion", "Space Station", station),
		designOrder(true, fort, "Watch", "Orbital Fort", parts(empty, of(4, "Laser"), of(1, "Cow-hide Shield"), empty, empty)),
		build(item(game.ProductShip, scout, 1), item(game.ProductStarbase, better, 1), item(game.ProductAlchemy, 0, 500)),
		deletion(true, present),
	)
	assert.False(t, planet(t, after, homeworld).Starbase)
	queue := queueAt(t, after)
	require.Len(t, queue, 2)
	require.Len(t, shown.Planets, 1)
	for i, line := range shown.Planets[0].Economy.Queue {
		assert.Equal(t, line.QueueItem, queue[i].QueueItem)
		assert.Equal(t, line.Name, queue[i].Name)
		assert.Equal(t, line.Cost, queue[i].Cost)
	}
	assert.Equal(t, "Bastion", queue[0].Name)
	require.Positive(t, queue[0].Percent)

	// The host would build it for nothing
	_, after = playAsShown(t, p, deletion(true, better))
	assert.False(t, planet(t, after, homeworld).Starbase)
	queue = queueAt(t, after)
	require.Len(t, queue, 1)
	assert.Equal(t, game.ProductAlchemy, queue[0].Kind)

	playAsShown(t, p, build(item(game.ProductStarbase, fort, 1)))
	assert.Equal(t, "Watch", planet(t, playUntilEmpty(t, p), homeworld).StarbaseDesign)
}

// The planet pays the difference, as the queue says before.
func TestBetterStarbase(t *testing.T) {
	p := newParty(t, "engine")
	stronger := slices.Clone(designIn(t, p.turn(t).StarbaseDesigns, 0).Slots)
	stronger[1] = of(9, "X-Ray Laser")
	shown, _ := playAsShown(t, p, noResearch, designOrder(true, 1, "Bastion", "Space Station", stronger), build(item(game.ProductStarbase, 1, 1)))
	price := shown.Planets[0].Economy.Queue[0].Cost
	require.Less(t, price.Resources, shown.StarbaseDesigns[1].Cost.Resources/4)
	home := planet(t, playUntilEmpty(t, p), homeworld)
	assert.Equal(t, "Bastion", home.StarbaseDesign)
	assert.Equal(t, 1, home.Economy.Starbase.Design)
}

// The host refuses the orders of a player whose designs are not theirs, and then there is no new year for anyone.
func TestDesignsOfTheSecondPlayer(t *testing.T) {
	const second, made, spare = 1, 9, 10
	p := newParty(t, "thief")
	probe := parts(of(1, "Quick Jump 5"), game.Fitting{}, game.Fitting{})
	p.give(t, second, []game.Order{designOrder(false, made, "Probe", "Scout", probe), designOrder(false, spare, "Spare", "Scout", probe)})
	p.play(t)
	assert.Equal(t, "Probe", designIn(t, p.turnOf(t, second).Designs, made).Name)

	p.give(t, second, []game.Order{designOrder(false, made, "Better Probe", "Scout", probe), deletion(false, spare)})
	p.play(t)
	after := p.turnOf(t, second)
	assert.Equal(t, "Better Probe", designIn(t, after.Designs, made).Name)
	assert.False(t, slices.ContainsFunc(after.Designs, func(d game.Design) bool { return d.ID == spare }))
}
