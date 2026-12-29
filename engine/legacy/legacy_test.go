package legacy_test

import (
	"bytes"
	"encoding/json"
	"flag"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/neper-stars/houston/blocks"
	"github.com/neper-stars/houston/parser"
	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"github.com/neper-stars/stars-modernclient/engine/game"
	"github.com/neper-stars/stars-modernclient/engine/legacy"
)

var update = flag.Bool("update", false, "write the example that the tests of the interface read")

func read(t *testing.T, elem ...string) []byte {
	t.Helper()
	data, err := os.ReadFile(filepath.Join(append([]string{"..", "..", "testdata"}, elem...)...))
	require.NoError(t, err)
	return data
}

func TestLoad(t *testing.T) {
	turn, err := legacy.Load(read(t, "map", "game.xy"), read(t, "map", "game.m1"), nil)
	require.NoError(t, err)
	assert.Equal(t, "Minefield01", turn.Game)
	assert.Equal(t, 2480, turn.Year)
	assert.Equal(t, 0, turn.Player)
	assert.Len(t, turn.Planets, 32)
	assert.Len(t, turn.Fleets, 14)
	owned := 0
	for _, p := range turn.Planets {
		assert.NotEmpty(t, p.Name)
		if p.Owner != nil && *p.Owner == turn.Player {
			owned++
		}
	}
	assert.Equal(t, 13, owned)
	assert.NotEmpty(t, turn.Scanners)

	// As on the screen of the original game: game-screen2.png in testdata/scenario-map of houston
	sparta := turn.Planets[12]
	assert.Equal(t, "Sparta", sparta.Name)
	assert.Equal(t, game.Point{X: 1201, Y: 1307}, sparta.Point)
	assert.Equal(t, 134000, sparta.Population)
	require.NotNil(t, sparta.Value)
	assert.Equal(t, 69, *sparta.Value)
	require.NotNil(t, sparta.Terraformed)
	assert.Equal(t, 76, sparta.Terraformed.Value)
	assert.Equal(t, *sparta.Value, sparta.Terraformed.Alone.Gravity, "immune")
	for _, value := range []int{sparta.Terraformed.Alone.Temperature, sparta.Terraformed.Alone.Radiation} {
		assert.GreaterOrEqual(t, value, *sparta.Value)
		assert.LessOrEqual(t, value, sparta.Terraformed.Value)
	}
	assert.GreaterOrEqual(t, sparta.Economy.MostMines, sparta.Economy.MaxMines)
	assert.GreaterOrEqual(t, sparta.Economy.MostFactories, sparta.Economy.MaxFactories)
	for _, field := range turn.Minefields {
		assert.NotEmpty(t, field.Type)
		assert.NotEmpty(t, field.Technology)
		assert.GreaterOrEqual(t, field.Mines, field.Radius*field.Radius)
		assert.Positive(t, field.Decay)
	}
	// 4.88g, 64°C and 23mR. The interface converts them.
	assert.Equal(t, &game.Environment{Gravity: 87, Temperature: 66, Radiation: 23}, sparta.Environment)
	assert.Nil(t, turn.Race.Gravity, "immune")
	assert.Equal(t, &game.Range{Low: 12, High: 88}, turn.Race.Temperature)
}

func TestRules(t *testing.T) {
	// The thieves live in the universe that tests/host/newgame defines
	turn, err := legacy.Load(read(t, "thief", "game.xy"), read(t, "thief", "game.m1"), nil)
	require.NoError(t, err)
	assert.Equal(t, game.Rules{
		UniverseSize: 1, Density: 1, StartingDistance: 0,
		OwnsPercentOfPlanetsValue: 20,
		AttainTechInFields:        true, AttainTechInFieldsTechValue: 26, AttainTechInFieldsFieldsValue: 4,
		ExceedScoreOfValue: 1000, ExceedNextPlayerScoreByValue: 20, HasProductionCapacityOfValue: 10,
		OwnsCapitalShipsValue: 10, HaveHighestScoreAfterYearsValue: 30,
		WinnerMustMeet: 1, MinYearsBeforeWinner: 200,
	}, turn.Rules)
}

func TestHistory(t *testing.T) {
	universe, m, h := read(t, "map", "game.xy"), read(t, "map", "game.m1"), read(t, "map", "game.h1")
	now, err := legacy.Load(universe, m, nil)
	require.NoError(t, err)
	turn, err := legacy.Load(universe, m, h)
	require.NoError(t, err)
	old := 0
	for i, p := range turn.Planets {
		present := now.Planets[i]
		if present.Reported != nil {
			assert.Equal(t, turn.Year, *present.Reported, p.Name)
			assert.Equal(t, turn.Year, *p.Reported, p.Name)
			assert.Equal(t, present.Owner, p.Owner, p.Name)
			assert.Equal(t, present.Installations, p.Installations, p.Name)
			continue
		}
		assert.Nil(t, present.Value, p.Name)
		if p.Reported != nil {
			old++
			assert.Less(t, *p.Reported, turn.Year, p.Name)
			assert.NotEqual(t, &turn.Player, p.Owner, p.Name)
			assert.Nil(t, p.Installations, p.Name)
			assert.Nil(t, p.Mined, p.Name)
		}
	}
	assert.Positive(t, old)

	_, err = legacy.Load(read(t, "engine", "game.xy"), read(t, "engine", "game.m1"), h)
	require.ErrorIs(t, err, legacy.ErrOtherGame)
	_, err = legacy.Load(universe, m, m)
	require.ErrorIs(t, err, legacy.ErrInvalidFile)
}

// The history was written by the original engine, from the same earlier turns.
func TestLoadAfter(t *testing.T) {
	universe, now := read(t, "years", "game.xy"), read(t, "years", "2417.m1")
	first, second := read(t, "years", "2412.m1"), read(t, "years", "2414.m1")
	want, err := legacy.Load(universe, now, read(t, "years", "game.h1"))
	require.NoError(t, err)
	turn, err := legacy.LoadAfter(universe, now, [][]byte{second, first})
	require.NoError(t, err)
	assert.Equal(t, want, turn)

	forgotten, err := legacy.Load(universe, now, nil)
	require.NoError(t, err)
	alone, err := legacy.LoadAfter(universe, now, nil)
	require.NoError(t, err)
	assert.Equal(t, forgotten, alone)
	assert.NotEqual(t, forgotten.Planets, turn.Planets)

	_, err = legacy.LoadAfter(universe, first, [][]byte{second})
	require.ErrorIs(t, err, legacy.ErrInvalidFile, "a later turn")
	_, err = legacy.LoadAfter(universe, now, [][]byte{read(t, "scores", "game.m2")})
	require.ErrorIs(t, err, legacy.ErrOtherGame)
}

func TestIdentifier(t *testing.T) {
	id := func(folder, turn string) string {
		loaded, err := legacy.Load(read(t, folder, "game.xy"), read(t, folder, turn), nil)
		require.NoError(t, err)
		return loaded.ID
	}
	assert.Len(t, id("map", "game.m1"), 16)
	assert.Equal(t, id("engine", "game.m1"), id("engine", "game.m2"), "two players of a game")
	assert.NotEqual(t, id("map", "game.m1"), id("objects", "game.m1"), nil)
}

func TestShips(t *testing.T) {
	turn, err := legacy.Load(read(t, "map", "game.xy"), read(t, "map", "game.m1"), nil)
	require.NoError(t, err)
	names := map[int]string{}
	for _, d := range turn.Designs {
		assert.NotEmpty(t, d.Name)
		names[d.ID] = d.Name
	}
	for _, f := range turn.Fleets {
		ships := 0
		for _, s := range f.Composition {
			ships += s.Ships
			assert.NotNil(t, s.Class, f.Name)
			if f.Owner == turn.Player {
				assert.Contains(t, names, s.Design, f.Name)
			}
		}
		assert.Equal(t, f.Ships, ships, f.Name)
	}
}

// As in expected.json of testdata/scenario-mineral-packet/batch2 in houston, that comes from the screens of the original.
func TestPackets(t *testing.T) {
	turn, err := legacy.Load(read(t, "packets", "game.xy"), read(t, "packets", "game.m1"), nil)
	require.NoError(t, err)
	names := map[int]string{}
	for _, p := range turn.Planets {
		names[p.ID] = p.Name
	}
	seen := map[game.Point]game.Packet{}
	for _, p := range turn.Packets {
		seen[p.Point] = p
	}
	for _, want := range []struct {
		place       game.Point
		warp        int
		destination string
		minerals    game.Minerals
	}{
		{game.Point{X: 1439, Y: 1485}, 7, "Tsagigla'lal", game.Minerals{Ironium: 120, Boranium: 120, Germanium: 120}},
		{game.Point{X: 1399, Y: 1359}, 6, "Ice Patch", game.Minerals{Ironium: 120, Boranium: 120, Germanium: 120}},
		{game.Point{X: 1363, Y: 1354}, 6, "Ice Patch", game.Minerals{Ironium: 80, Boranium: 80, Germanium: 80}},
		{game.Point{X: 1310, Y: 1346}, 5, "Ice Patch", game.Minerals{Ironium: 240, Boranium: 40, Germanium: 40}},
		{game.Point{X: 1305, Y: 1345}, 8, "Ice Patch", game.Minerals{Ironium: 30, Boranium: 30, Germanium: 323}},
	} {
		got, ok := seen[want.place]
		require.True(t, ok, want.place)
		assert.Equal(t, want.warp, got.Warp)
		assert.Equal(t, want.destination, names[got.Destination])
		assert.Equal(t, want.minerals, got.Minerals)
	}
}

// What the file has, but the game does not show.
func TestMessages(t *testing.T) {
	turn, err := legacy.Load(read(t, "packets", "game.xy"), read(t, "packets", "game.m1"), nil)
	require.NoError(t, err)
	danger, found := 0, 0
	for _, m := range turn.Messages {
		assert.Nil(t, m.From)
		assert.False(t, m.Filtered, "without the history, nothing is filtered")
		assert.NotContains(t, m.Text, `\`)
		switch {
		case strings.HasPrefix(m.Text, "A mass packet appears to be on a collision course with "):
			danger++
			require.NotNil(t, m.Goto)
			assert.Equal(t, game.GotoPlace, m.Goto.Kind)
		case strings.HasPrefix(m.Text, "You have found a new "):
			found++
			require.NotNil(t, m.Goto)
			assert.Equal(t, game.GotoPlanet, m.Goto.Kind)
		}
	}
	// As the original engine
	assert.Equal(t, []int{4, 68}, []int{danger, found})

	turn, err = legacy.Load(read(t, "map", "game.xy"), read(t, "map", "game.m1"), read(t, "map", "game.h1"))
	require.NoError(t, err)
	require.Len(t, turn.Messages, 32)
	for _, m := range turn.Messages {
		assert.True(t, m.Filtered, m.Text)
	}
}

// The numbers are those of a screenshot of the original (houston/testdata/scenario-history/scores.png).
func TestScores(t *testing.T) {
	turn, err := legacy.Load(read(t, "scores", "game.xy"), read(t, "scores", "game.m2"), read(t, "scores", "game.h2"))
	require.NoError(t, err)
	require.NotEmpty(t, turn.Scores)
	last := turn.Scores[len(turn.Scores)-1]
	second := 2
	assert.Equal(t, game.Score{
		Player: turn.Player, Year: turn.Year, Rank: &second, Score: 29, Resources: 143, Planets: 1, Starbases: 1,
		UnarmedShips: 5, EscortShips: 2, TechLevels: 18, Met: last.Met,
	}, last)
	for i, s := range turn.Scores {
		assert.Equal(t, turn.Player, s.Player, "the others are secret")
		if i > 0 {
			assert.Equal(t, turn.Scores[i-1].Year+1, s.Year)
			assert.NotNil(t, turn.Scores[len(turn.Scores)-1].Rank)
		}
	}
	assert.Len(t, turn.Victory.Conditions, 7)
}

// What the original engine calculates.
func TestResearch(t *testing.T) {
	turn, err := legacy.Load(read(t, "scores", "game.xy"), read(t, "scores", "game.m2"), read(t, "scores", "game.h2"))
	require.NoError(t, err)
	number := func(n int) *int { return &n }
	assert.Equal(t, game.ResearchStatus{
		Fields: []game.Field{
			{Name: game.Energy, Level: 3, Needed: number(188), Years: number(3)},
			{Name: game.Weapons, Level: 3, Needed: number(390), Years: number(5)},
			{Name: game.Propulsion, Level: 3, Needed: number(390), Years: number(5)},
			{Name: game.Construction, Level: 3, Needed: number(390), Years: number(5)},
			{Name: game.Electronics, Level: 3, Needed: number(390), Years: number(5)},
			{Name: game.Biotechnology, Level: 3, Needed: number(683), Years: number(9)},
		},
		Current: game.Energy, Next: game.SameField, Percent: 15, Resources: 143, Budget: 78, LastYear: 54,
		BleedingEdge: true,
	}, turn.Research)
}

// What the original engine calculates, and writes.
func TestRace(t *testing.T) {
	turn, err := legacy.Load(read(t, "scores", "game.xy"), read(t, "scores", "game.m2"), read(t, "scores", "game.h2"))
	require.NoError(t, err)
	race := turn.Race
	assert.Equal(t, "Hobbits", race.PluralName)
	assert.Equal(t, 12, race.AdvantagePoints)
	assert.Equal(t, "Surface minerals", race.LeftoverPoints)
	assert.Equal(t, 5, race.HabitableOdds)
	assert.Equal(t, 20, race.Growth)
	assert.Equal(t, "Jack of All Trades", race.PrimaryTrait.Name)
	assert.Contains(t, race.PrimaryTrait.Text, "does not specialize in a single area")
	assert.Equal(t, 1000, race.ColonistsPerResource)
	assert.Equal(t, &game.Installation{Output: 12, Cost: 9, Operated: 12}, race.Factories)
	assert.Equal(t, &game.Installation{Output: 10, Cost: 4, Operated: 12}, race.Mines)
	require.Len(t, race.LesserTraits, 1)
	assert.Equal(t, "Bleeding Edge Technology", race.LesserTraits[0].Name)
	assert.Equal(t, game.CostsExtra, race.ResearchCosts[game.Biotechnology])
	assert.Equal(t, game.CostsStandard, race.ResearchCosts[game.Energy])
	assert.Zero(t, race.ExpensiveFieldsStartAt)
}

// What the original engine calculates, and writes.
func TestTechnologies(t *testing.T) {
	turn, err := legacy.Load(read(t, "scores", "game.xy"), read(t, "scores", "game.m2"), read(t, "scores", "game.h2"))
	require.NoError(t, err)
	technologies := map[string]game.Technology{}
	for _, technology := range turn.Technologies {
		technologies[technology.Name] = technology
	}
	assert.Len(t, technologies, len(turn.Technologies), "the names are unique")
	number := func(n int) *int { return &n }

	cost := game.Cost{Minerals: game.Minerals{Ironium: 4, Germanium: 4}, Resources: 10}
	assert.Equal(t, game.Technology{
		Name: "Cow-hide Shield", Category: "Shields", Levels: map[game.TechField]int{game.Energy: 3}, Useful: true, Research: number(0),
		BleedingEdge: true, Cost: cost, Mass: 1,
		Stats: []game.Stat{{Name: "Shield Strength", Value: "40"}}, Part: &game.Part{Kind: game.ShieldPart, Cost: cost, Shields: 40},
	}, technologies["Cow-hide Shield"])
	fort := technologies["Orbital Fort"]
	assert.Equal(t, 34, fort.Cost.Resources, "half of the price, as the game shows it")
	assert.Equal(t, []string{"This starbase hull does not have a space dock and can not build ships."}, fort.Texts)

	mizer := technologies["Fuel Mizer"]
	assert.Nil(t, mizer.Research)
	assert.False(t, mizer.Useful)
	assert.Equal(t, "This engine requires the lesser racial trait 'Improved fuel efficiency'.", mizer.Requirement)
	assert.Equal(t, 9, mizer.SafeWarp)
	assert.Equal(t, 10, technologies["Trans-Star 10"].SafeWarp)

	battery := technologies["Missile Battery"]
	assert.Equal(t, number(718), battery.Research)
	assert.Len(t, battery.Coverage, 5)
	assert.InDelta(t, 0.8674, battery.Coverage[4].Standard, 0.0001)

	for _, secret := range []string{"Mega Poly Shell", "Enigma Pulsar", "Mini Morph", "Genesis Device", "Jump Gate"} {
		assert.NotContains(t, technologies, secret, "only the Mystery Trader gives it")
	}
}

// What the original engine calculates for the command pane.
func TestCommandPane(t *testing.T) {
	turn, err := legacy.Load(read(t, "map", "game.xy"), read(t, "map", "game.m1"), nil)
	require.NoError(t, err)
	distance := func(n int) *int { return &n }
	type fleet struct {
		fuel, cargo int
		distance    *int
		uses        []int
	}
	fleets := map[int]fleet{}
	for _, f := range turn.Fleets {
		if f.Orders == nil {
			continue
		}
		uses := []int{}
		for _, w := range f.Route {
			uses = append(uses, w.Fuel)
		}
		fleets[f.Number] = fleet{f.Orders.FuelCapacity, f.Orders.CargoCapacity, f.Orders.Range, uses}
	}
	assert.Equal(t, map[int]fleet{
		0: {300, 0, distance(908), []int{}}, 1: {450, 210, distance(53), []int{22, 417}}, 2: {400, 0, distance(579), []int{}},
		3: {400, 0, distance(141), []int{}}, 4: {450, 210, distance(259), []int{35, 507}}, 6: {600, 0, distance(1511), []int{}},
		11: {200, 25, distance(625), []int{}},
	}, fleets)

	for _, p := range turn.Planets {
		if p.ID != 21 {
			continue
		}
		require.NotNil(t, p.Economy)
		assert.Equal(t, 2379, p.Economy.Available)
		assert.Equal(t, 582, p.Economy.OperatingMines)
		assert.Equal(t, "SDI", p.Economy.DefenseType)
		assert.Equal(t, &game.PlanetScanner{Name: "Snooper 320X", Normal: 320, Penetrating: 160}, p.Economy.Scanner)
		assert.Equal(t, &game.Starbase{Armor: 500, Shields: 800}, p.Economy.Starbase)
		return
	}
	t.Error("no homeworld")
}

// Ram scoops burn nothing, and make fuel: the range is infinite.
func TestInfiniteRange(t *testing.T) {
	turn, err := legacy.Load(read(t, "battle", "game.xy"), read(t, "battle", "game.m1"), nil)
	require.NoError(t, err)
	infinite := []int{}
	for _, f := range turn.Fleets {
		if f.Orders != nil && f.Orders.Range == nil {
			infinite = append(infinite, f.Number)
		}
	}
	assert.Equal(t, []int{4, 12}, infinite)
}

// As the original engine, and as the texts of the messages.
func TestBattles(t *testing.T) {
	turn, err := legacy.Load(read(t, "battle", "game.xy"), read(t, "battle", "game.m1"), nil)
	require.NoError(t, err)
	require.Len(t, turn.Battles, 1)
	battle := turn.Battles[0]
	require.NotNil(t, battle.Planet)
	assert.Equal(t, 392, *battle.Planet)
	assert.Equal(t, 2, battle.Sides)
	assert.Equal(t, game.Forces{Units: 4, Dead: 1}, battle.Ours)
	assert.Equal(t, game.Forces{Units: 2, Dead: 1}, battle.Theirs)

	gotos := map[game.GotoKind]*game.Goto{}
	for _, m := range turn.Messages {
		if m.Goto != nil {
			gotos[m.Goto.Kind] = m.Goto
		}
	}
	require.Contains(t, gotos, game.GotoBattles)
	require.Contains(t, gotos, game.GotoBattle)
	assert.Equal(t, game.Goto{Kind: game.GotoBattle, Number: battle.ID, Point: battle.Point}, *gotos[game.GotoBattle])
}

// The schedules are those of the original engine.
func TestForecast(t *testing.T) {
	turn, err := legacy.Load(read(t, "packets", "game.xy"), read(t, "packets", "game.m1"), nil)
	require.NoError(t, err)
	schedules := map[int][][2]int{}
	for _, p := range turn.Planets {
		if p.Economy != nil {
			for _, item := range p.Economy.Queue {
				schedules[p.ID] = append(schedules[p.ID], [2]int{item.First, item.Last})
			}
		}
	}
	// A starbase and what waits for it
	assert.Equal(t, [][2]int{{5, 5}, {5, 5}, {5, 5}, {5, 5}, {5, 5}, {5, 5}, {5, 5}, {6, 10}, {10, 12}, {12, 16}, {17, 17}}, schedules[186])
	// Alchemy before something else is only made when needed
	require.Len(t, schedules[105], 18)
	assert.Equal(t, [][2]int{{0, 0}, {1, 1}, {-1, -1}, {0, 0}, {0, 0}, {1, 1}, {1, 1}}, schedules[105][11:])
}

func TestFairPlay(t *testing.T) {
	turn, err := legacy.Load(read(t, "map", "game.xy"), read(t, "map", "game.m1"), nil)
	require.NoError(t, err)
	for _, p := range turn.Planets {
		if p.Owner == nil || *p.Owner != turn.Player {
			assert.Nil(t, p.Installations, p.Name)
		}
	}
	for _, f := range turn.Fleets {
		if f.Owner != turn.Player {
			assert.Empty(t, f.Route, f.Name)
			require.NotNil(t, f.Seen, f.Name)
		}
	}
	hidden := 0
	objects, err := legacy.Load(read(t, "objects", "game.xy"), read(t, "objects", "game.m1"), nil)
	require.NoError(t, err)
	require.Len(t, objects.Traders, 2)
	for _, trader := range objects.Traders {
		assert.False(t, trader.Met)
	}
	assert.Len(t, objects.Packets, 1)
	assert.Len(t, objects.Wormholes, 2)
	for _, w := range objects.Wormholes {
		if w.Destination == nil {
			hidden++
		}
	}
	assert.Equal(t, 2, hidden, "the player went through none of them")
}

// The decoders in Elm are tested with this example: both sides must agree on it.
func TestExample(t *testing.T) {
	turn, err := legacy.Load(read(t, "map", "game.xy"), read(t, "map", "game.m1"), nil)
	require.NoError(t, err)
	got, err := json.Marshal(turn)
	require.NoError(t, err)
	// Inside an Elm module, because elm-test cannot read files
	module := "module Example exposing (turn)\n\n{-| Written by `mise r test:example`. Do not edit.\n-}\n\n\nturn : String\nturn =\n    \"\"\"" +
		string(bytes.ReplaceAll(got, []byte(`\`), []byte(`\\`))) + "\"\"\"\n"
	path := filepath.Join("..", "..", "web", "tests", "Example.elm")
	if *update {
		require.NoError(t, os.WriteFile(path, []byte(module), 0o600))
	}
	want, err := os.ReadFile(path)
	require.NoError(t, err)
	assert.Equal(t, string(want), module, "the JSON changed: run `mise r test:example`, and check the decoders")
}

func TestLoadErrors(t *testing.T) {
	universe, turn := read(t, "map", "game.xy"), read(t, "map", "game.m1")
	t.Run("swapped files", func(t *testing.T) {
		_, err := legacy.Load(turn, universe, nil)
		assert.ErrorIs(t, err, legacy.ErrInvalidFile)
	})
	t.Run("empty", func(t *testing.T) {
		_, err := legacy.Load(nil, nil, nil)
		assert.ErrorIs(t, err, legacy.ErrInvalidFile)
	})
	t.Run("another game", func(t *testing.T) {
		_, err := legacy.Load(universe, read(t, "engine", "game.m1"), nil)
		assert.ErrorIs(t, err, legacy.ErrOtherGame)
	})
	t.Run("damaged files never panic", func(*testing.T) {
		for size := range turn {
			_, _ = legacy.Load(universe, turn[:size], nil)
		}
		for i := range turn {
			damaged := bytes.Clone(turn)
			damaged[i] ^= 0xFF
			_, _ = legacy.Load(universe, damaged, nil)
		}
	})
}

func TestCompile(t *testing.T) {
	universe, turn := read(t, "engine", "game.xy"), read(t, "engine", "game.m1")
	x, err := legacy.Compile(universe, turn, []game.Order{{Research: &game.Research{Percent: 42, Current: game.Weapons, Next: game.LowestField}}})
	require.NoError(t, err)

	list, err := parser.FileData(x).BlockList()
	require.NoError(t, err)
	header, ok := list[0].(blocks.FileHeader)
	require.True(t, ok)
	assert.True(t, header.TurnSubmitted())
	var research []blocks.ResearchChangeBlock
	for _, b := range list {
		if r, ok := b.(blocks.ResearchChangeBlock); ok {
			research = append(research, r)
		}
	}
	require.Len(t, research, 1)
	assert.Equal(t, 42, research[0].BudgetPercent)
	assert.Equal(t, 1, research[0].CurrentField)
	assert.Equal(t, 7, research[0].NextField)
}

func TestCompileErrors(t *testing.T) {
	universe, turn := read(t, "engine", "game.xy"), read(t, "engine", "game.m1")
	_, err := legacy.Compile(universe, turn, []game.Order{{Research: &game.Research{Percent: 101, Current: game.Energy, Next: game.SameField}}})
	assert.ErrorIs(t, err, game.ErrInvalidOrder)
	_, err = legacy.Compile(universe, turn, []game.Order{{}})
	assert.ErrorIs(t, err, game.ErrInvalidOrder)
	_, err = legacy.Compile(universe, turn, []game.Order{{Research: &game.Research{Percent: 10, Current: game.LowestField, Next: game.SameField}}})
	assert.ErrorIs(t, err, game.ErrInvalidOrder)
	_, err = legacy.Compile(universe, turn, []game.Order{{Research: &game.Research{Percent: 10, Current: game.Energy, Next: "magic"}}})
	assert.ErrorIs(t, err, game.ErrInvalidOrder)
	_, err = legacy.Compile(universe, universe, nil)
	assert.ErrorIs(t, err, legacy.ErrInvalidFile)
}

// A new hull leads to the designs.
func TestGotoDesigns(t *testing.T) {
	turn, err := legacy.Load(read(t, "hull", "game.xy"), read(t, "hull", "game.m1"), nil)
	require.NoError(t, err)
	hulls := 0
	for _, m := range turn.Messages {
		if strings.Contains(m.Text, "go to the Ship Design dialog") {
			hulls++
			assert.Equal(t, &game.Goto{Kind: game.GotoDesigns}, m.Goto, m.Text)
		}
	}
	assert.Equal(t, 1, hulls)
}
