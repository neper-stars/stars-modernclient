// Command newgame makes games of testdata with stars-host.
//
// usage: STARS_HOST=... newgame thief|gatling|demolition FOLDER
package main

import (
	"errors"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"

	"github.com/neper-stars/houston/orders"
	"github.com/neper-stars/houston/race"
	"github.com/neper-stars/houston/store"

	"github.com/neper-stars/stars-modernclient/engine/game"
	"github.com/neper-stars/stars-modernclient/engine/legacy"
)

const players = 2

// A small and normal universe, with players that start close to each other.
const definition = `%s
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

// patience is how many years each step can last.
const patience = 40

var errTooLong = errors.New("it lasts too long")

func main() {
	games := map[string]func(world) error{"thief": world.thief, "gatling": world.gatling, "demolition": world.demolition}
	if len(os.Args) != 3 || games[os.Args[1]] == nil {
		fmt.Fprintln(os.Stderr, "usage: STARS_HOST=... newgame thief|gatling|demolition FOLDER")
		os.Exit(1)
	}
	w := world{dir: os.Args[2], host: os.Getenv("STARS_HOST")}
	if err := games[os.Args[1]](w); err != nil {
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

// player is a race with its first letters in capitals, singular and plural.
type player struct {
	singular, plural string
	trait            int
	others           []int // the lesser traits
	growth           int   // lower, to pay for the traits
}

func (w world) create(title string, list [players]player) error {
	for i, p := range list {
		b := race.New()
		b.Name(p.singular, p.plural)
		b.PRT(p.trait)
		for _, trait := range p.others {
			b.AddLRT(trait)
		}
		b.GrowthRate(p.growth)
		r, err := b.Finish()
		if err != nil {
			return err
		}
		file, err := store.CreateRaceFile(r, i+1)
		if err != nil {
			return err
		}
		if err := w.write(fmt.Sprintf("game.r%d", i+1), file); err != nil {
			return err
		}
	}
	if err := w.write("game.def", fmt.Appendf(nil, definition, title)); err != nil {
		return err
	}
	return w.run(0, "-s7", "-a", "game.def")
}

// grow is the first year: factories, mines and research.
func (w world) grow(next game.TechField) error {
	given := [players][]game.Order{}
	for player := range given {
		turn, err := w.turn(player)
		if err != nil {
			return err
		}
		given[player] = []game.Order{
			{Research: &game.Research{Percent: 50, Current: game.Energy, Next: next}},
			{Production: &game.Queue{Planet: home(turn).ID, Items: []game.QueueItem{auto(game.ProductFactory), auto(game.ProductMine)}}},
		}
	}
	return w.play(given)
}

type need struct {
	field game.TechField
	level int
}

// study lasts until both players have their technologies, one after the other.
func (w world) study(needs [players][]need) error {
	for range patience {
		given, done := [players][]game.Order{}, true
		for player, list := range needs {
			turn, err := w.turn(player)
			if err != nil {
				return err
			}
			for _, n := range list {
				if level(turn, n.field) < n.level {
					given[player] = []game.Order{{Research: &game.Research{Percent: 100, Current: n.field, Next: game.SameField}}}
					done = false
					break
				}
			}
			if done && player == players-1 {
				fmt.Println(turn.Year, "the technologies are there")
				return nil
			}
		}
		if err := w.play(given); err != nil {
			return err
		}
	}
	return errTooLong
}

func level(turn *game.Turn, name game.TechField) int {
	for _, field := range turn.Research.Fields {
		if field.Name == name {
			return field.Level
		}
	}
	return 0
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
