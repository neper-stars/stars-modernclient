// Compares what the map and the summaries show with the reports that the original engine writes (-dmpf), for
// all the turns in folders. This is how we know that we read turns as the original does.
//
// usage: compare STARS_HOST FOLDER...
package main

import (
	"fmt"
	"io/fs"
	"math"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"slices"
	"sort"
	"strconv"
	"strings"
	"sync"

	"github.com/neper-stars/stars-modernclient/engine/game"
	"github.com/neper-stars/stars-modernclient/engine/legacy"
	"github.com/neper-stars/stars-modernclient/engine/rules"
)

var (
	pattern = regexp.MustCompile(`(?i)^(.*)\.m(\d+)$`)
	number  = regexp.MustCompile(`-?\d+`)

	mu       sync.Mutex
	checked  = map[string]int{}
	wrong    = map[string]int{}
	examples = map[string][]string{}
	refused  []string
	turns    int
)

func check(field, where, expected, got string) {
	mu.Lock()
	defer mu.Unlock()
	checked[field]++
	if expected == got {
		return
	}
	wrong[field]++
	if len(examples[field]) < 6 {
		examples[field] = append(examples[field], fmt.Sprintf("%s: original %q, ours %q", where, expected, got))
	}
}

func find(dir, name string) []byte {
	entries, _ := os.ReadDir(dir)
	for _, e := range entries {
		if strings.EqualFold(e.Name(), name) {
			b, _ := os.ReadFile(filepath.Join(dir, e.Name()))
			return b
		}
	}
	return nil
}

// table reads tab separated values with a header. Production is quoted, and holds no tab.
func table(path string) []map[string]string {
	data, err := os.ReadFile(path)
	if err != nil {
		return nil
	}
	lines := strings.Split(strings.TrimRight(string(data), "\r\n"), "\r\n")
	head := strings.Split(lines[0], "\t")
	rows := []map[string]string{}
	for _, line := range lines[1:] {
		row := map[string]string{}
		for i, v := range strings.Split(line, "\t") {
			if i < len(head) {
				row[strings.TrimSuffix(head[i], " %")] = strings.TrimSuffix(v, "%")
			}
		}
		rows = append(rows, row)
	}
	return rows
}

func or0(s string) string {
	if s == "" {
		return "0"
	}
	return s
}

func minerals(m *game.Minerals) [3]string {
	if m == nil {
		return [3]string{"0", "0", "0"}
	}
	return [3]string{strconv.Itoa(m.Ironium), strconv.Itoa(m.Boranium), strconv.Itoa(m.Germanium)}
}

func orders(where string, row map[string]string, f *game.Fleet, plans []game.BattlePlan) {
	o := f.Orders
	plan := ""
	for _, p := range plans {
		if p.ID == o.BattlePlan {
			plan = p.Name
		}
	}
	check("orders: battle plan", where, row["Battle Plan"], plan)
	check("orders: mass", where, row["Mass"], strconv.Itoa(o.Mass))
	check("orders: cloak", where, row["Cloak"], strconv.Itoa(o.Cloak))
	check("orders: mines", where, row["Laying"], strconv.Itoa(o.Mines))
	check("orders: sweep", where, row["Sweep"], strconv.Itoa(o.Sweeps))

	// The report has the task of the present place when the fleet stays for it, and else the next one
	stays, delayed := false, false
	if o.Here != nil {
		waits := slices.ContainsFunc(o.Here.Transports, func(t game.Transport) bool { return t.Action == game.WaitFor })
		delayed = waits || o.Here.Kind == game.TaskLayMines
		stays = delayed || o.Here.Kind == game.TaskMerge || o.Here.Kind == game.TaskScrap ||
			o.Here.Kind == game.TaskColonize && row["Planet"] != ""
	}
	destination, years := "-- ", "-- "
	if len(f.Route) > 0 {
		next := f.Route[0]
		if delayed {
			destination = "(Delayed)"
		} else if !stays {
			if destination = next.Name; destination == "" {
				destination = fmt.Sprintf("Space (%d, %d)", next.X, next.Y)
			}
			years = "Never"
			switch {
			case next.Years != nil:
				years = fmt.Sprintf("%dy", *next.Years)
			case next.Gate != game.GateFine:
				years = string(next.Gate)
			}
		}
		if next.Stargate {
			check("orders: stargate", where, strings.ToLower(strings.TrimSpace(row["ETA"])), strings.ToLower(strings.TrimSpace(years)))
		} else {
			check("orders: years", where, strings.TrimSpace(row["ETA"]), strings.TrimSpace(years))
		}
	}
	check("orders: destination", where, strings.TrimSpace(row["Destination"]), strings.TrimSpace(destination))

	shown := o.Here
	if !stays && (shown == nil || shown.Kind != game.TaskRoute) && len(f.Route) > 0 {
		shown = f.Route[0].Task
	}
	name := taskName(shown)
	if strings.HasPrefix(name, "Load Exactly") {
		name = "--" // PszGetTaskName forgets this one
	}
	check("orders: task", where, strings.Replace(strings.TrimSpace(row["Task"]), "(no task here)", "--", 1), name)
}

// taskName follows PszGetTaskName in report.c of the original.
func taskName(t *game.Task) string {
	if t == nil {
		return "--"
	}
	switch t.Kind {
	case game.TaskTransport:
		return transportName(t.Transports)
	case game.TaskLayMines:
		if t.Years != nil {
			return fmt.Sprintf("Lay Mine Field  %dy", *t.Years)
		}
	case game.TaskPatrol:
		if t.Range != nil {
			return fmt.Sprintf("Patrol  %dly", *t.Range)
		}
	default:
	}
	return map[game.TaskKind]string{
		game.TaskColonize: "Colonize", game.TaskRemoteMine: "Remote Mining", game.TaskMerge: "Merge with Fleet",
		game.TaskScrap: "Scrap Fleet", game.TaskLayMines: "Lay Mine Field", game.TaskPatrol: "Patrol",
		game.TaskRoute: "Route", game.TaskTransfer: "Transfer Fleet",
	}[t.Kind]
}

func transportName(list []game.Transport) string {
	by := map[string]game.Transport{}
	for _, t := range list {
		by[t.Cargo] = t
	}
	first := by["ironium"].Action
	colonists := by["colonists"].Action
	if by["fuel"].Action == game.LoadDunnage && (colonists == "" || colonists == game.UnloadAll && first == game.UnloadAll) &&
		by["boranium"].Action == first && by["germanium"].Action == first {
		if quick := map[game.TransportAction]string{game.LoadAll: "QuikLoad", game.UnloadAll: "QuikDrop", game.WaitFor: "WaitLoad"}[first]; quick != "" {
			return quick
		}
	}
	// The last action of this list, and the last cargo that has it
	names := []struct {
		action game.TransportAction
		format string
	}{
		{game.SetWaypointTo, "Set Waypoint to %d"}, {game.SetAmountTo, "Set Amount to %d"}, {game.LoadDunnage, "Load Dunnage"},
		{game.WaitFor, "Wait for %d%%"}, {game.FillTo, "Fill Up to %d%%"}, {game.UnloadExactly, "Unload Exactly %d"},
		{game.LoadExactly, "Load Exactly %d"}, {game.UnloadAll, "Unload All"}, {game.LoadAll, "Load All Available"},
	}
	for _, name := range names {
		for _, cargo := range []string{"fuel", "colonists", "germanium", "boranium", "ironium"} {
			t := by[cargo]
			if t.Action != name.action {
				continue
			}
			switch {
			case name.action == game.LoadDunnage && cargo == "fuel":
				return "Load Optimal"
			case !strings.Contains(name.format, "%d"):
				return name.format
			case strings.Contains(name.format, "%%"):
				return fmt.Sprintf(name.format, t.Amount)
			case cargo == "fuel":
				return fmt.Sprintf(name.format+"mg", t.Amount)
			}
			return fmt.Sprintf(name.format+"kT", t.Amount)
		}
	}
	return "Transport"
}

func economy(where string, row map[string]string, turn *game.Turn, p game.Planet) {
	e := p.Economy
	check("economy: resources", where, row["Resources"], strconv.Itoa(e.Resources))
	capacity := 0
	if p.MaxPopulation > 0 {
		capacity = min(999, (p.Population*100+p.MaxPopulation/2)/p.MaxPopulation)
	}
	check("economy: capacity", where, row["Cap"], strconv.Itoa(capacity))
	// The original forgets the zero of 5.07%
	percent := math.Floor(e.Coverage * 100)
	check("economy: coverage", where, row["Def"], fmt.Sprintf("%d.%d", int(percent), int(e.Coverage*10000-percent*100+1e-3)))
	name := func(id *int) string {
		for _, other := range turn.Planets {
			if id != nil && other.ID == *id {
				return other.Name
			}
		}
		return ""
	}
	packets := " 0"
	if e.Packets != nil {
		packets = fmt.Sprintf("%s %d", name(&e.Packets.Planet), e.Packets.Warp)
	}
	check("economy: driver", where, row["Driver"]+" "+row["Warp"], packets)
	check("economy: route", where, row["Route"], name(e.Route))
	// The report has the first line that will be built. After the mark of its schedule, the number has 5 places,
	// and its first character also tells how to draw the line.
	first := row["Production Queue"]
	if strings.Contains(first, "Queue is Empty") {
		first = ""
	}
	for _, item := range e.Queue {
		if item.Last <= 0 {
			continue
		}
		count, named := strings.CutSuffix(first, item.Name)
		found := named && strings.HasPrefix(count, mark(item)) && strings.HasSuffix(strings.TrimRight(count, "*"), strconv.Itoa(item.Count))
		check("economy: queue", where+" "+first+fmt.Sprintf(", we have %+v", item), "true", strconv.FormatBool(found))
		return
	}
	check("economy: queue", where, first, "")
}

// mark is how the original draws a line of a queue (FProdItemLine in planet.c).
func mark(item game.Production) string {
	switch {
	case item.First == rules.Unscheduled && !item.Auto:
		return "!"
	case item.First > 1:
		return " "
	case item.Last == 1:
		return "*"
	default:
		return "#"
	}
}

func compare(host, root, path string) {
	m := pattern.FindStringSubmatch(filepath.Base(path))
	dir, player := filepath.Dir(path), m[2]
	rel, _ := filepath.Rel(root, path)
	universe, past := find(dir, m[1]+".xy"), find(dir, m[1]+".h"+player)
	if universe == nil {
		return
	}
	data, _ := os.ReadFile(path)
	turn, err := legacy.Load(universe, data, past)
	if err != nil {
		check("load", rel, "", err.Error())
		return
	}
	tmp, _ := os.MkdirTemp("", "compare")
	defer func() { _ = os.RemoveAll(tmp) }()
	_ = os.WriteFile(filepath.Join(tmp, "game.xy"), universe, 0o600)
	_ = os.WriteFile(filepath.Join(tmp, "game.m"+player), data, 0o600)
	if past != nil {
		_ = os.WriteFile(filepath.Join(tmp, "game.h"+player), past, 0o600)
	}
	_ = os.WriteFile(filepath.Join(tmp, "stars.ini"), []byte("[Misc]\r\nNewReports=1\r\n"), 0o600) // all the columns
	cmd := exec.Command(host, "--ini", "stars.ini", "-dmpf", "game.m"+player)                      //nolint:gosec // the program that the developer chose
	cmd.Dir = tmp
	if out, err := cmd.CombinedOutput(); err != nil {
		mu.Lock()
		refused = append(refused, rel+": "+strings.TrimSpace(string(out)))
		mu.Unlock()
		return
	}
	mu.Lock()
	turns++
	mu.Unlock()

	planets := map[string]game.Planet{}
	for _, p := range turn.Planets {
		planets[p.Name] = p
	}
	for _, row := range table(filepath.Join(tmp, "game.map")) {
		p, ok := planets[row["Name"]]
		check("map: place", rel+" "+row["Name"], row["X"]+","+row["Y"]+" true", fmt.Sprintf("%d,%d %v", p.X, p.Y, ok))
	}

	races := map[string]int{}
	known := map[string]bool{}
	scanners := map[string][2]int{}
	scans := func(place, normal, penetrating string) {
		n, _ := strconv.Atoi(normal)
		p, _ := strconv.Atoi(penetrating)
		if n > 0 || p > 0 {
			scanners[place] = [2]int{max(n, scanners[place][0]), max(p, scanners[place][1])}
		}
	}
	for _, row := range table(filepath.Join(tmp, "game.p"+player)) {
		name := row["Planet Name"]
		known[name] = true
		p := planets[name]
		where := rel + " " + name
		check("planet: owned", where, strconv.FormatBool(row["Owner"] != ""), strconv.FormatBool(p.Owner != nil))
		if p.Owner != nil && row["Owner"] != "" {
			if _, ok := races[row["Owner"]]; !ok {
				races[row["Owner"]] = *p.Owner
			}
			check("planet: owner", where, strconv.Itoa(races[row["Owner"]]), strconv.Itoa(*p.Owner))
		}
		check("planet: starbase", where, strconv.FormatBool(row["Starbase Type"] != ""), strconv.FormatBool(p.Starbase))
		check("planet: starbase design", where, row["Starbase Type"], p.StarbaseDesign)
		age := "never"
		if p.Reported != nil {
			age = strconv.Itoa(turn.Year - *p.Reported)
		}
		check("planet: age", where, row["Report Age"], age)
		check("planet: population", where, or0(row["Population"]), strconv.Itoa(p.Population))
		value := ""
		if p.Value != nil {
			value = strconv.Itoa(*p.Value)
		}
		check("planet: value", where, row["Value"], value)
		if p.Terraformed != nil {
			value = strconv.Itoa(p.Terraformed.Value)
		}
		check("planet: terraformed", where, row["Terra"], value)
		surface, mined, concentration := minerals(p.Surface), minerals(p.Mined), minerals(p.Concentration)
		for i, mineral := range []string{"Iron", "Bora", "Germ"} {
			check("planet: surface", where+" "+mineral, or0(row["S "+mineral]), surface[i])
			check("planet: concentration", where+" "+mineral, or0(row[mineral+" MC"]), concentration[i])
			// The report does not count what fleets mine: it has nothing, or -1. test:host checks those.
			if mr := row[mineral+" MR"]; mr != "-1" && (mr != "" || p.Owner != nil) {
				check("planet: mined", where+" "+mineral, or0(mr), mined[i])
			}
		}
		temperature, radiation := "", ""
		if p.Environment != nil {
			temperature, radiation = strconv.Itoa((p.Environment.Temperature-50)*4), strconv.Itoa(p.Environment.Radiation)
		}
		check("planet: temperature", where, number.FindString(row["Temp"]), temperature)
		check("planet: radiation", where, number.FindString(row["Rad"]), radiation)
		mines, factories := "", ""
		if p.Installations != nil {
			mines, factories = strconv.Itoa(p.Installations.Mines), strconv.Itoa(p.Installations.Factories)
		}
		check("planet: mines", where, row["Mines"], mines)
		check("planet: factories", where, row["Factories"], factories)
		if p.Economy != nil {
			economy(where, row, turn, p)
		}
		scans(fmt.Sprintf("%d,%d", p.X, p.Y), row["Scan"], row["Pen"])
	}
	for _, p := range turn.Planets {
		if p.Reported != nil {
			check("planet: known", rel+" "+p.Name, "true", strconv.FormatBool(known[p.Name]))
		}
	}

	ours := map[string][]game.Fleet{}
	key := func(owner, x, y, name string) string { return owner + " " + x + "," + y + " " + name }
	for _, f := range turn.Fleets {
		ours[strconv.Itoa(f.Owner+1)] = append(ours[strconv.Itoa(f.Owner+1)], f)
	}
	rows := table(filepath.Join(tmp, "game.f"+player))
	check("fleet: count", rel, strconv.Itoa(len(rows)), strconv.Itoa(len(turn.Fleets)))
	for _, row := range rows {
		where := rel + " " + key(row["Owner"], row["X"], row["Y"], row["Fleet Name"])
		var f *game.Fleet
		for i, c := range ours[row["Owner"]] {
			if strconv.Itoa(c.X) == row["X"] && strconv.Itoa(c.Y) == row["Y"] && strings.HasSuffix(row["Fleet Name"], c.Name) {
				f = &ours[row["Owner"]][i]
			}
		}
		check("fleet: found", where, "true", strconv.FormatBool(f != nil))
		if f == nil {
			continue
		}
		check("fleet: ships", where, row["Ship Cnt"], strconv.Itoa(f.Ships))
		cargo := game.Cargo{}
		if f.Cargo != nil {
			cargo = *f.Cargo
		}
		check("fleet: cargo", where, strings.Join([]string{row["Iron"], row["Bora"], row["Germ"], row["Col"], row["Fuel"]}, " "),
			fmt.Sprintf("%d %d %d %d %d", cargo.Ironium, cargo.Boranium, cargo.Germanium, cargo.Colonists/100, cargo.Fuel))
		warp := 0
		if f.Seen != nil {
			warp = f.Seen.Warp
			// The report leaves out the cargo that the player does not see, but the screen of the original
			// (DrawMineSurvey in mineui.c) shows the mass that we have
			if mass, _ := strconv.Atoi(row["Mass"]); f.Cargo != nil || f.Seen.Mass < mass {
				check("fleet: mass", where, row["Mass"], strconv.Itoa(f.Seen.Mass))
			}
		} else if len(f.Route) > 0 {
			if warp = f.Route[0].Warp; f.Route[0].Stargate {
				warp = 11
			}
		}
		if f.Orders != nil {
			orders(where, row, f, turn.BattlePlans)
		}
		check("fleet: warp", where, row["Warp"], strconv.Itoa(warp))
		if f.Seen == nil {
			scans(row["X"]+","+row["Y"], row["Scan"], row["Pen"])
		}
	}
	have := map[string][2]int{}
	for _, s := range turn.Scanners {
		k := fmt.Sprintf("%d,%d", s.X, s.Y)
		have[k] = [2]int{s.Range, s.Penetrating}
		check("scanner: extra", rel+" "+k, fmt.Sprint(scanners[k]), fmt.Sprint(have[k]))
	}
	for k := range scanners {
		check("scanner: missing", rel+" "+k, fmt.Sprint(scanners[k]), fmt.Sprint(have[k]))
	}
}

func main() {
	if len(os.Args) < 3 {
		fmt.Fprintln(os.Stderr, "usage: compare STARS_HOST FOLDER...")
		os.Exit(2)
	}
	host, err := filepath.Abs(os.Args[1])
	if err != nil {
		panic(err)
	}
	limit := make(chan bool, 6)
	var wait sync.WaitGroup
	for _, root := range os.Args[2:] {
		_ = filepath.WalkDir(root, func(path string, d fs.DirEntry, _ error) error {
			if !d.IsDir() && pattern.MatchString(filepath.Base(path)) {
				wait.Go(func() {
					limit <- true
					defer func() { <-limit }()
					compare(host, root, path)
				})
			}
			return nil
		})
	}
	wait.Wait()
	fields := []string{}
	for f := range checked {
		fields = append(fields, f)
	}
	sort.Strings(fields)
	fmt.Println("turns compared", turns, "refused", len(refused))
	for _, f := range fields {
		fmt.Printf("%-24s %7d checked %6d different\n", f, checked[f], wrong[f])
		for _, e := range examples[f] {
			fmt.Println("     ", e)
		}
	}
	sort.Strings(refused)
	for _, r := range refused { // for example those with a password
		fmt.Println("refused", r)
	}
	differences := 0
	for _, n := range wrong {
		differences += n
	}
	if differences > 0 || turns == 0 {
		os.Exit(1)
	}
}
