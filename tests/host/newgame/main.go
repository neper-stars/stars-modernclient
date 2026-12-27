// Command newgame makes the game in testdata/thief with stars-host: a Super Stealth player, who has the scanner that shows
// the cargo of others, visits an Interstellar Traveler, who has two planets with stargates.
//
// usage: STARS_HOST=... newgame FOLDER
package main

import (
	"errors"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"

	"github.com/neper-stars/houston/blocks"
	"github.com/neper-stars/houston/data"
	"github.com/neper-stars/houston/orders"
	"github.com/neper-stars/houston/race"
	"github.com/neper-stars/houston/store"

	"github.com/neper-stars/stars-modernclient/engine/game"
	"github.com/neper-stars/stars-modernclient/engine/legacy"
)

const (
	thief = iota
	traveler
	players
)

// A small and normal universe, with players that start close to each other.
const definition = `Thief
1 1 0
0 0 0 0 0 0 0
2
game.r1
game.r2
0
1 26 4
0
0
0
0
0
1 200
game.xy`

// scannerDesign is a free number, for the ship with the scanner.
const scannerDesign = 9

// patience is how many years each step can last.
const patience = 40

var errTooLong = errors.New("it lasts too long")

func main() {
	if len(os.Args) != 2 {
		fmt.Fprintln(os.Stderr, "usage: STARS_HOST=... newgame FOLDER")
		os.Exit(1)
	}
	w := world{dir: os.Args[1], host: os.Getenv("STARS_HOST")}
	if err := w.make(); err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
}

type world struct{ dir, host string }

func (w world) path(name string) string { return filepath.Join(w.dir, name) }

func (w world) write(name string, content []byte) error {
	return os.WriteFile(w.path(name), content, 0o600)
}

// run needs the status that the host has when it did the work: it is not the same for a new game and for a turn.
func (w world) run(status int, args ...string) error {
	cmd := exec.Command(w.host, args...) //nolint:gosec // the program that the developer chose
	cmd.Dir = w.dir
	out, err := cmd.CombinedOutput()
	var failed *exec.ExitError
	if err != nil && !errors.As(err, &failed) {
		return err
	}
	if cmd.ProcessState.ExitCode() != status {
		return fmt.Errorf("stars-host: status %d %s", cmd.ProcessState.ExitCode(), out)
	}
	return nil
}

func (w world) turn(player int) (*game.Turn, error) {
	universe, err := os.ReadFile(w.path("game.xy"))
	if err != nil {
		return nil, err
	}
	file, err := os.ReadFile(w.path(fmt.Sprintf("game.m%d", player+1)))
	if err != nil {
		return nil, err
	}
	return legacy.Load(universe, file, nil)
}

// play gives the orders of both players, and generates the next turn.
func (w world) play(given [players][]game.Order) error {
	universe, err := os.ReadFile(w.path("game.xy"))
	if err != nil {
		return err
	}
	for player, list := range given {
		file, err := os.ReadFile(w.path(fmt.Sprintf("game.m%d", player+1)))
		if err != nil {
			return err
		}
		compiled, err := legacy.Compile(universe, file, list)
		if err != nil {
			return err
		}
		if err := w.write(fmt.Sprintf("game.x%d", player+1), compiled); err != nil {
			return err
		}
	}
	return w.next()
}

func (w world) next() error { return w.run(1, "-s1234", "-g1", "game.hst") }

// special gives the orders that our engine does not have yet.
func (w world) special(player int, order func(*orders.File) error) error {
	file, err := os.ReadFile(w.path(fmt.Sprintf("game.m%d", player+1)))
	if err != nil {
		return err
	}
	f, err := orders.New(file, orders.Registration{})
	if err != nil {
		return err
	}
	if err := order(f); err != nil {
		return err
	}
	compiled, err := f.Bytes()
	if err != nil {
		return err
	}
	return w.write(fmt.Sprintf("game.x%d", player+1), compiled)
}

func (w world) create() error {
	for player, trait := range []int{race.PRTSuperStealth, race.PRTInterstellarTraveler} {
		b := race.New()
		b.Name([]string{"Thief", "Traveler"}[player], []string{"Thieves", "Travelers"}[player])
		b.PRT(trait)
		b.GrowthRate(13) // to pay for the trait
		r, err := b.Finish()
		if err != nil {
			return err
		}
		file, err := store.CreateRaceFile(r, player+1)
		if err != nil {
			return err
		}
		if err := w.write(fmt.Sprintf("game.r%d", player+1), file); err != nil {
			return err
		}
	}
	if err := w.write("game.def", []byte(definition)); err != nil {
		return err
	}
	return w.run(0, "-s7", "-a", "game.def")
}

func home(turn *game.Turn) game.Planet {
	for _, p := range turn.Planets {
		if p.Homeworld && p.Economy != nil {
			return p
		}
	}
	return game.Planet{}
}

func auto(kind game.ProductKind) game.QueueItem {
	return game.QueueItem{Product: game.Product{Kind: kind}, Auto: true, Count: 50}
}

func (w world) make() error {
	if err := w.create(); err != nil {
		return err
	}
	start := [players][]game.Order{}
	for player := range start {
		turn, err := w.turn(player)
		if err != nil {
			return err
		}
		start[player] = []game.Order{
			{Research: &game.Research{Percent: 50, Current: game.Energy, Next: game.Biotechnology}},
			{Production: &game.Queue{Planet: home(turn).ID, Items: []game.QueueItem{auto(game.ProductFactory), auto(game.ProductMine)}}},
		}
	}
	if err := w.play(start); err != nil {
		return err
	}
	if err := w.study(); err != nil {
		return err
	}

	// The traveler lets the thief use the stargates
	parts := []orders.Part{
		{Category: blocks.ItemCategoryEngine, ID: data.EngineQuickJump5, Count: 1},
		{Category: blocks.ItemCategoryScanner, ID: data.ScannerPickPocket, Count: 1},
	}
	if err := errors.Join(
		w.special(thief, func(f *orders.File) error {
			return f.CreateDesign(scannerDesign, orders.Design{Name: "Pickpocket", Hull: data.HullSmallFreighter, Parts: parts})
		}),
		w.special(traveler, func(f *orders.File) error { return f.Relations([]int{1, 0}) }),
	); err != nil {
		return err
	}
	if err := w.next(); err != nil {
		return err
	}
	return w.visit()
}

// study lasts until the thief can make the scanner.
func (w world) study() error {
	for range patience {
		turn, err := w.turn(thief)
		if err != nil {
			return err
		}
		levels := map[game.TechField]int{}
		for _, field := range turn.Research.Fields {
			levels[field.Name] = field.Level
		}
		field := game.Energy
		if levels[field] >= 4 {
			field = game.Biotechnology
		}
		if levels[field] >= 4 {
			fmt.Println(turn.Year, "the thief has the technology")
			return nil
		}
		if err := w.play([players][]game.Order{thief: {{Research: &game.Research{Percent: 100, Current: field, Next: game.SameField}}}}); err != nil {
			return err
		}
	}
	return errTooLong
}

// load gives the traveler something to steal.
func (w world) load(from game.Planet) error {
	turn, err := w.turn(traveler)
	if err != nil {
		return err
	}
	for _, f := range turn.Fleets {
		if f.Owner == traveler && f.Orders.CargoCapacity > 200 {
			with := game.Target{Kind: game.TargetPlanet, Number: from.ID, Point: from.Point}
			cargo := game.Cargo{Minerals: game.Minerals{Ironium: 100}, Colonists: 500}
			return w.play([players][]game.Order{traveler: {{Transfer: &game.CargoTransfer{Fleet: f.Number, With: with, Load: cargo}}}})
		}
	}
	return errors.New("the traveler has no freighter")
}

// visit builds the ship and lasts until it is at the homeworld of the traveler.
func (w world) visit() error {
	theirs, err := w.turn(traveler)
	if err != nil {
		return err
	}
	mine, err := w.turn(thief)
	if err != nil {
		return err
	}
	there := home(theirs)
	to := game.Target{Kind: game.TargetPlanet, Number: there.ID, Point: there.Point}
	ship := game.QueueItem{Product: game.Product{Kind: game.ProductShip, Design: scannerDesign}, Count: 2}
	given := [players][]game.Order{thief: {
		{Research: &game.Research{Percent: 0, Current: game.Energy, Next: game.SameField}},
		{Production: &game.Queue{Planet: home(mine).ID, Items: []game.QueueItem{ship}}},
	}}
	for range patience {
		if err := w.play(given); err != nil {
			return err
		}
		given = [players][]game.Order{}
		if mine, err = w.turn(thief); err != nil {
			return err
		}
		for _, f := range mine.Fleets {
			if f.Owner != thief || f.Composition[0].Design != scannerDesign {
				continue
			}
			if f.Point == there.Point {
				fmt.Println(mine.Year, "the thief is there")
				return w.load(there)
			}
			if len(f.Route) == 0 {
				given[thief] = append(given[thief], game.Order{Route: &game.Route{Fleet: f.Number, Legs: []game.Leg{{To: to, Warp: 6}}}})
			}
		}
	}
	return errTooLong
}
