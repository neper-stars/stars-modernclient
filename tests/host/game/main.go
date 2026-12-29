// Command game is a small neper for one player against the computer, to test complete games: it serves the page, takes the
// orders and lets stars-host generate the turns. After each turn, it compares the orders with their effect.
//
//	game new FOLDER RACE    creates a game for one player alone, with their race file (.r1); needs STARS_HOST
//	game solo FOLDER PORT   lets a person play it: each year is generated when they ask for it
//	game serve FOLDER PORT  the same for the robot of play.js; both need STARS_HOST and a game in the folder
//	game compare FOLDER     compares again the turns of a game that was played
//
// The folder keeps each turn and its orders as JSON.
package main

import (
	"encoding/json"
	"errors"
	"fmt"
	"maps"
	"net/http"
	"os"
	"os/exec"
	"path/filepath"
	"slices"
	"strconv"
	"strings"
	"time"

	"github.com/neper-stars/stars-modernclient/engine/game"
	"github.com/neper-stars/stars-modernclient/engine/legacy"
	"github.com/neper-stars/stars-modernclient/tests/host/game/referee"
)

func main() {
	if err := run(os.Args[1:]); err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
}

func run(args []string) error {
	switch {
	case len(args) == 3 && args[0] == "new":
		return folder(args[1]).create(args[2])
	case len(args) == 3 && args[0] == "solo":
		return serve(folder(args[1]), args[2], "&generates")
	case len(args) == 3 && args[0] == "serve":
		return serve(folder(args[1]), args[2], "")
	case len(args) == 2 && args[0] == "compare":
		return folder(args[1]).compare()
	default:
		return errors.New("usage: game new FOLDER RACE | game solo FOLDER PORT | game serve FOLDER PORT | game compare FOLDER")
	}
}

type folder string

func (f folder) read(name string) ([]byte, error) { return os.ReadFile(filepath.Join(string(f), name)) }

func (f folder) write(name string, data []byte) error {
	return os.WriteFile(filepath.Join(string(f), name), data, 0o600)
}

func (f folder) load(name string, v any) error {
	data, err := f.read(name)
	if err != nil {
		return err
	}
	return json.Unmarshal(data, v)
}

func turnName(year int) string   { return fmt.Sprintf("turn-%d.json", year) }
func ordersName(year int) string { return fmt.Sprintf("orders-%d.json", year) }

// A small and normal universe with one player, who cannot win by conditions.
const alone = `Solo
1 1 2
0 0 0 0 0 0 0
1
game.r1
0
1 26 4
0
0
0
0
0
1 200
game.xy
`

// create never touches a game that exists.
func (f folder) create(race string) error {
	host, err := hostProgram()
	if err != nil {
		return err
	}
	if _, err := f.read("game.hst"); err == nil {
		return fmt.Errorf("there is already a game in %s", f)
	}
	data, err := os.ReadFile(race) //nolint:gosec // the file that the player chose
	if err != nil {
		return err
	}
	if err := os.MkdirAll(string(f), 0o750); err != nil {
		return err
	}
	if err := errors.Join(f.write("game.r1", data), f.write("game.def", []byte(alone))); err != nil {
		return err
	}
	cmd := exec.Command(host, "-a", "game.def") //nolint:gosec // the program of the player
	cmd.Dir = string(f)
	if out, err := cmd.CombinedOutput(); err != nil {
		return fmt.Errorf("stars-host: %w %s", err, out)
	}
	_, err = f.read("game.hst")
	return err
}

func hostProgram() (string, error) {
	if host := os.Getenv("STARS_HOST"); host != "" {
		return host, nil
	}
	host, err := exec.LookPath("stars-host")
	if err != nil {
		return "", errors.New("STARS_HOST is not set, and stars-host is not in the PATH")
	}
	return host, nil
}

// The page of astrum around the client: the token means nothing here.
const outside = `<!DOCTYPE html><title>Game</title>
<iframe src="/play/?session=game%s" onload="this.focus()" style="position: fixed; inset: 0; width: 100%%; height: 100%%; border: 0"></iframe>
<script>
addEventListener("message", ({ source, origin, data }) => {
	if (data.type === "stars-modernclient:token" && origin === location.origin) source.postMessage({ ...data, token: "none" }, origin);
});
</script>`

// parameters are added to the address of the client.
func serve(f folder, port, parameters string) error {
	host, err := hostProgram()
	if err != nil {
		return err
	}
	turn, err := f.next()
	if err != nil {
		return err
	}
	mux := http.NewServeMux()
	mux.HandleFunc("GET /{$}", func(w http.ResponseWriter, _ *http.Request) { _, _ = fmt.Fprintf(w, outside, parameters) })
	client := http.StripPrefix("/play/", http.FileServer(http.Dir("build/neper")))
	mux.HandleFunc("GET /play/", func(w http.ResponseWriter, request *http.Request) {
		// Else a browser may keep the client of an earlier build
		w.Header().Set("Cache-Control", "no-store")
		client.ServeHTTP(w, request)
	})
	const session = "/api/v1/sessions/game/turn"
	mux.HandleFunc("GET "+session+"/latest/state", func(w http.ResponseWriter, _ *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		_ = json.NewEncoder(w).Encode(turn)
	})
	mux.HandleFunc("PUT "+session+"/{year}/orders", func(w http.ResponseWriter, request *http.Request) {
		after, err := f.play(host, turn, request)
		if err != nil {
			fmt.Fprintln(os.Stderr, turn.Year, err)
			w.WriteHeader(http.StatusBadRequest)
			_ = json.NewEncoder(w).Encode(map[string]string{"message": err.Error()})
			return
		}
		turn = after
	})
	server := &http.Server{Addr: "127.0.0.1:" + port, Handler: mux, ReadHeaderTimeout: time.Minute}
	fmt.Printf("http://%s/\n", server.Addr)
	return server.ListenAndServe()
}

// next reads the turn that the player has now, and keeps it.
func (f folder) next() (*game.Turn, error) {
	universe, err := f.read("game.xy")
	if err != nil {
		return nil, err
	}
	file, err := f.read("game.m1")
	if err != nil {
		return nil, err
	}
	names, err := filepath.Glob(filepath.Join(string(f), "past-*.m1"))
	if err != nil {
		return nil, err
	}
	earlier := [][]byte{}
	for _, name := range names {
		past, err := f.read(filepath.Base(name))
		if err != nil {
			return nil, err
		}
		earlier = append(earlier, past)
	}
	turn, err := legacy.LoadAfter(universe, file, earlier)
	if err != nil {
		return nil, err
	}
	data, err := json.Marshal(turn)
	if err != nil {
		return nil, err
	}
	return turn, f.write(turnName(turn.Year), data)
}

// play takes the orders of the player as neper does, and gives the next turn.
func (f folder) play(host string, turn *game.Turn, request *http.Request) (*game.Turn, error) {
	var submission game.Submission
	if err := json.NewDecoder(request.Body).Decode(&submission); err != nil {
		return nil, err
	}
	if request.PathValue("year") != strconv.Itoa(turn.Year) || submission.Schema != game.Schema {
		return nil, fmt.Errorf("orders for %s in version %d", request.PathValue("year"), submission.Schema)
	}
	universe, err := f.read("game.xy")
	if err != nil {
		return nil, err
	}
	file, err := f.read("game.m1")
	if err != nil {
		return nil, err
	}
	orders, err := legacy.Compile(universe, file, submission.Orders)
	if err != nil {
		return nil, err
	}
	kept, err := json.Marshal(submission.Orders)
	if err != nil {
		return nil, err
	}
	if err := errors.Join(f.write("game.x1", orders), f.write(ordersName(turn.Year), kept), f.write(fmt.Sprintf("past-%d.m1", turn.Year), file)); err != nil {
		return nil, err
	}

	// Without a seed, the host takes the time
	cmd := exec.Command(host, fmt.Sprintf("-s%d", turn.Year), "-g1", "game.hst") //nolint:gosec // the program of the tests
	cmd.Dir = string(f)
	out, err := cmd.CombinedOutput()
	var status *exec.ExitError
	if !errors.As(err, &status) || status.ExitCode() != 1 { // 1 is for a generated turn
		return nil, fmt.Errorf("stars-host: %w %s", err, out)
	}
	after, err := f.next()
	if err != nil {
		return nil, err
	}

	// The year is generated: a problem here must not keep the player in the one before. The command compare finds it again
	if report, err := referee.Compare(turn, submission.Orders, after); err != nil {
		fmt.Fprintln(os.Stderr, turn.Year, err)
	} else {
		show(report)
	}
	return after, nil
}

func show(report *referee.Report) {
	for _, d := range report.Differences {
		fmt.Println(report.Year, d)
	}
}

func (f folder) compare() error {
	names, err := filepath.Glob(filepath.Join(string(f), "orders-*.json"))
	if err != nil {
		return err
	}
	slices.Sort(names)
	checked, explained, wrong, given := map[string]int{}, map[string]int{}, map[string]int{}, map[string]int{}
	for _, name := range names {
		year, err := strconv.Atoi(strings.TrimSuffix(strings.TrimPrefix(filepath.Base(name), "orders-"), ".json"))
		if err != nil {
			return err
		}
		var before, after game.Turn
		var orders []game.Order
		if err := errors.Join(f.load(turnName(year), &before), f.load(ordersName(year), &orders), f.load(turnName(year+1), &after)); err != nil {
			return err
		}
		for _, order := range orders {
			var fields map[string]any
			text, err := json.Marshal(order)
			if err != nil {
				return err
			}
			if err := json.Unmarshal(text, &fields); err != nil {
				return err
			}
			for kind := range fields {
				given[kind]++
			}
		}
		report, err := referee.Compare(&before, orders, &after)
		if err != nil {
			return fmt.Errorf("%d: %w", year, err)
		}
		show(report)
		for what, count := range report.Checked {
			checked[what] += count
		}
		for _, d := range report.Differences {
			if d.Reason != "" {
				explained[d.Check]++
			} else {
				wrong[d.Check]++
			}
		}
	}
	fmt.Printf("%d years, orders: %v\n", len(names), given)
	for _, what := range slices.Sorted(maps.Keys(checked)) {
		fmt.Printf("%-36s %6d checked %4d different with a reason %4d without\n", what, checked[what], explained[what], wrong[what])
	}
	if len(wrong) > 0 {
		return fmt.Errorf("not as promised: %v", wrong)
	}
	return nil
}
