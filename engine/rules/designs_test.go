package rules_test

import (
	"strings"
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"github.com/neper-stars/stars-modernclient/engine/game"
	"github.com/neper-stars/stars-modernclient/engine/rules"
)

// The figures of real designs are compared with the ones of the original in tests/host and engine/legacy.

func resources(n int) game.Cost { return game.Cost{Resources: n} }

// yard is what the player can build designs from.
func yard() ([]game.Technology, game.DesignRules) {
	known, unknown := 0, 500
	engine := &game.PartEngine{Burns: []int{0, 0, 25, 100, 100, 100, 180, 500, 800, 900, 1080}, BattleWarp: 6}
	part := func(name string, mass, cost int, p game.Part) game.Technology {
		p.Cost = resources(cost)
		return game.Technology{Name: name, Mass: mass, Research: &known, Part: &p}
	}
	hull := func(name string, mass, cost int, h game.Hull) game.Technology {
		h.Cost, h.MineFactor = resources(cost), 1
		return game.Technology{Name: name, Mass: mass, Research: &known, Hull: &h}
	}
	slot := func(count int, kinds ...game.PartKind) game.Slot { return game.Slot{Count: count, Kinds: kinds} }
	engines := game.Slot{Count: 2, Kinds: []game.PartKind{game.EnginePart}, Required: true}
	secret := part("Secret", 1, 1, game.Part{Kind: game.ArmorPart})
	secret.Research = &unknown
	return []game.Technology{
		part("Engine", 10, 4, game.Part{Kind: game.EnginePart, Engine: engine}),
		part("Plate", 50, 5, game.Part{Kind: game.ArmorPart, Armor: 75}),
		part("Shield", 1, 3, game.Part{Kind: game.ShieldPart, Shields: 25}),
		part("Laser", 1, 5, game.Part{Kind: game.BeamPart, Weapon: &game.PartWeapon{Power: 10, Range: 1, SweepRange: to(1)}}),
		part("Eye", 2, 3, game.Part{Kind: game.ScannerPart, Scanner: &game.PartRanges{Normal: 50}}),
		part("Hidden", 2, 3, game.Part{Kind: game.ElectricalPart, Cloak: 70}),
		secret,
		hull("Boat", 30, 20, game.Hull{
			Slots: []game.Slot{engines, slot(3, game.ArmorPart, game.ShieldPart, game.BeamPart), slot(1, game.ScannerPart, game.ElectricalPart)},
			Armor: 100, FuelCapacity: 100, CargoCapacity: 20, Initiative: 2, Refuses: map[string]string{"Hidden": "No."},
		}),
		hull("Dock", 0, 100, game.Hull{Starbase: true, Dock: to(200), Slots: []game.Slot{slot(10, game.BeamPart, game.ShieldPart)}, Armor: 250}),
		hull("Base", 0, 300, game.Hull{Starbase: true, Slots: []game.Slot{slot(20, game.BeamPart, game.ShieldPart)}, Armor: 500}),
	}, game.DesignRules{Ships: 16, Starbases: 10, NameLength: 31, Pictures: 4, InLine: 1020, ScannerFactor: 1}
}

func of(count int, part string) game.Fitting { return game.Fitting{Part: part, Count: count} }

func boat(slots ...game.Fitting) game.Blueprint {
	return game.Blueprint{Name: "Sloop", Hull: "Boat", Slots: slots}
}

func base(hull string, slot game.Fitting) game.Blueprint {
	return game.Blueprint{Name: hull + " of the player", Hull: hull, Slots: []game.Fitting{slot}}
}

func TestDesign(t *testing.T) {
	technologies, limits := yard()
	made := func(b game.Blueprint) game.Design {
		d, err := rules.NewWorkshop(technologies, limits).Design(b)
		require.NoError(t, err)
		return d
	}
	d := made(boat(of(2, "Engine"), of(3, "Laser"), of(1, "Eye")))
	assert.Equal(t, 30+20+3+2, d.Mass)
	assert.Equal(t, resources(20+8+15+3), d.Cost)
	assert.Equal(t, 100, d.Armor)
	assert.Equal(t, 30, d.Sweeps)
	assert.Equal(t, 4, d.Moves, "one square a round")
	assert.Equal(t, 30-30*2/10, d.Rating, "slow ships are worth less")
	assert.Equal(t, &game.DesignScanner{Normal: 50, Cloaks: 100}, d.Scanner)
	assert.Equal(t, 2, d.Engine.Count)
	assert.Equal(t, 2, d.Engine.Needed)
	assert.Zero(t, made(boat(of(0, ""), of(3, "Plate"), of(0, ""))).Moves)

	// The race of the player
	limits.ArmorLoss, limits.ShieldBonus, limits.ScannerFactor, limits.StarbaseDiscount = 50, 40, 2, 20
	d = made(boat(of(2, "Engine"), of(3, "Plate"), of(1, "Eye")))
	assert.Equal(t, 100+112, d.Armor)
	assert.Equal(t, 100, d.Scanner.Normal)
	assert.Equal(t, 105, made(boat(of(2, "Engine"), of(3, "Shield"), of(0, ""))).Shields)
	assert.Equal(t, resources(56), made(base("Dock", of(8, "Laser"))).Cost)

	_, err := rules.NewWorkshop(technologies, limits).Design(boat(of(1, "Nothing")))
	require.Error(t, err)
	_, err = rules.NewWorkshop(technologies, limits).Design(game.Blueprint{Hull: "Laser"})
	require.Error(t, err)
}

func TestStarbaseCost(t *testing.T) {
	technologies, limits := yard()
	w := rules.NewWorkshop(technologies, limits)
	present := base("Dock", of(10, "Laser"))
	for name, test := range map[string]struct {
		next game.Blueprint
		cost int
	}{
		"the same":            {base("Dock", of(10, "Laser")), 0},
		"less":                {base("Dock", of(4, "Laser")), 0},
		"another kind":        {base("Dock", of(10, "Shield")), 5}, // 3 of 10 at least, and half of the price for starbases
		"another hull":        {base("Base", of(20, "Laser")), 163},
		"empty where it was":  {base("Dock", of(0, "")), 0},
		"cheap one, half off": {base("Dock", of(1, "Laser")), 0},
	} {
		assert.Equal(t, resources(test.cost), w.StarbaseCost(test.next, present), name)
	}
	assert.Equal(t, "Base of the player (upgrade)", w.StarbaseName(base("Base", of(0, "")), present))
	assert.Equal(t, "Dock of the player (downgrade)", w.StarbaseName(present, base("Base", of(0, ""))))
	assert.Equal(t, "Dock of the player", w.StarbaseName(present, present))
}

func TestCheck(t *testing.T) {
	technologies, limits := yard()
	w := rules.NewWorkshop(technologies, limits)
	good := boat(of(2, "Engine"), of(1, "Laser"), of(0, ""))
	require.NoError(t, w.Check(good))
	change := func(f func(b *game.Blueprint)) game.Blueprint {
		b := boat(of(2, "Engine"), of(1, "Laser"), of(0, ""))
		f(&b)
		return b
	}
	for name, b := range map[string]game.Blueprint{
		"no name":          change(func(b *game.Blueprint) { b.Name = "" }),
		"long name":        change(func(b *game.Blueprint) { b.Name = strings.Repeat("x", 32) }),
		"no such picture":  change(func(b *game.Blueprint) { b.Picture = 4 }),
		"no such hull":     change(func(b *game.Blueprint) { b.Hull = "Raft" }),
		"a part as a hull": change(func(b *game.Blueprint) { b.Hull = "Laser" }),
		"slot missing":     change(func(b *game.Blueprint) { b.Slots = b.Slots[:2] }),
		"one engine":       boat(of(1, "Engine"), of(0, ""), of(0, "")),
		"too many":         boat(of(2, "Engine"), of(4, "Laser"), of(0, "")),
		"less than none":   boat(of(2, "Engine"), of(-1, "Laser"), of(0, "")),
		"other slot":       boat(of(2, "Engine"), of(1, "Eye"), of(0, "")),
		"no such part":     boat(of(2, "Engine"), of(1, "Oar"), of(0, "")),
		"not yet":          boat(of(2, "Engine"), of(1, "Secret"), of(0, "")),
		"refused":          boat(of(2, "Engine"), of(0, ""), of(1, "Hidden")),
	} {
		assert.Error(t, w.Check(b), name)
	}
}

// harbour is the small turn, with technologies and a starbase that has a design.
func harbour(t *testing.T) *game.Turn {
	t.Helper()
	turn := small()
	turn.Technologies, turn.DesignRules = yard()
	w := rules.NewWorkshop(turn.Technologies, turn.DesignRules)
	for id, b := range []game.Blueprint{base("Dock", of(2, "Laser")), base("Base", of(5, "Laser"))} {
		d, err := w.Design(b)
		require.NoError(t, err)
		d.ID = id
		turn.StarbaseDesigns = append(turn.StarbaseDesigns, d)
	}
	turn.StarbaseDesigns[0].Existing = 4
	turn.Planets[0].Economy.Products = w.Offers(turn.Designs, turn.StarbaseDesigns, &turn.StarbaseDesigns[0])
	return turn
}

func newShip(number int, slots ...game.Fitting) game.Order {
	return game.Order{Design: &game.DesignChange{DesignID: game.DesignID{Number: number}, Blueprint: boat(slots...)}}
}

func productsOf(p game.Planet) map[game.Product]string {
	list := map[game.Product]string{}
	for _, b := range p.Economy.Products {
		list[b.Product] = b.Name
	}
	return list
}

func TestDesignOrders(t *testing.T) {
	turn := harbour(t)
	ship := game.Product{Kind: game.ProductShip, Design: 7}
	light := newShip(7, of(2, "Engine"), of(1, "Laser"), of(0, ""))
	queue := game.Order{Production: &game.Queue{Items: []game.QueueItem{{Product: ship, Count: 2}}}}

	changes := preview(t, turn, light, queue)
	require.Len(t, changes.Designs, len(turn.Designs)+1)
	assert.Equal(t, "Sloop", changes.Designs[len(turn.Designs)].Name)
	home := changes.Planets[0]
	assert.Equal(t, "Sloop", productsOf(home)[ship])
	require.Len(t, home.Economy.Queue, 1)
	assert.Equal(t, resources(33), home.Economy.Queue[0].Cost)

	// The dock is for 200 kT
	heavy := newShip(7, of(2, "Engine"), of(3, "Plate"), of(0, ""))
	home = preview(t, turn, light, queue, heavy).Planets[0]
	assert.Contains(t, productsOf(home), ship, "just light enough")
	assert.Equal(t, resources(43), home.Economy.Queue[0].Cost)
	turn.Technologies[len(turn.Technologies)-2].Hull.Dock = to(199)
	home = preview(t, turn, light, queue, heavy).Planets[0]
	assert.NotContains(t, productsOf(home), ship)
	assert.Empty(t, home.Economy.Queue)

	for name, list := range map[string][]game.Order{
		"in use":        {{Design: &game.DesignChange{DesignID: game.DesignID{Starbase: true}, Blueprint: base("Dock", of(1, "Laser"))}}},
		"high number":   {newShip(16, of(2, "Engine"), of(0, ""), of(0, ""))},
		"no engines":    {newShip(7, of(0, ""), of(0, ""), of(0, ""))},
		"base as ship":  {{Design: &game.DesignChange{DesignID: game.DesignID{Number: 7}, Blueprint: base("Dock", of(1, "Laser"))}}},
		"nothing there": {{DeleteDesign: &game.DesignID{Number: 7}}},
	} {
		_, err := rules.Preview(turn, list)
		require.ErrorIs(t, err, game.ErrInvalidOrder, name)
	}
}

func TestDeletedDesigns(t *testing.T) {
	turn := harbour(t)
	changes := preview(t, turn, game.Order{DeleteDesign: &game.DesignID{Number: jumper}}, game.Order{DeleteDesign: &game.DesignID{Number: tanker}})
	assert.Equal(t, []int{3}, changes.Gone)
	require.Len(t, changes.Fleets, 1)
	assert.Len(t, changes.Fleets[0].Composition, 1)
	assert.Equal(t, 200-200*500/550, changes.Fleets[0].Cargo.Fuel)
	assert.Len(t, changes.Designs, len(turn.Designs)-2)

	upgrade := game.QueueItem{Product: game.Product{Kind: game.ProductStarbase, Design: 1}, Count: 1}
	changes = preview(t, turn, game.Order{Production: &game.Queue{Items: []game.QueueItem{upgrade}}}, game.Order{DeleteDesign: &game.DesignID{Starbase: true}})
	require.Len(t, changes.Planets, 4, "all of them lose it")
	home := changes.Planets[0]
	assert.False(t, home.Starbase)
	assert.Nil(t, home.Economy.Starbase)
	require.Len(t, home.Economy.Queue, 1)
	assert.Equal(t, "Base of the player", home.Economy.Queue[0].Name, "no upgrade any more")
	assert.Equal(t, changes.StarbaseDesigns[0].Cost, home.Economy.Queue[0].Cost)

	turn.StarbaseDesigns[0].Permanent = true
	_, err := rules.Preview(turn, []game.Order{{DeleteDesign: &game.DesignID{Starbase: true}}})
	require.ErrorIs(t, err, game.ErrInvalidOrder)
}
