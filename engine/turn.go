// Package engine reads the turns of Stars! and writes the orders, for the
// interface written in Elm. It runs in the browser: see cmd/wasm.
//
// It only gives what the game shows to a human. The turn file holds more than
// that: fields are copied one by one into the types of this package, and
// everything else stays hidden.
package engine

import (
	"errors"
	"fmt"
	"strings"

	"github.com/neper-stars/houston/blocks"
	"github.com/neper-stars/houston/parser"
	"github.com/neper-stars/houston/store"
)

// Schema is the version of the JSON given to the interface. Change it with the
// decoders in Elm.
const Schema = 1

const firstYear = 2400

var (
	// ErrInvalidFile is returned for files that cannot be read, or of another kind.
	ErrInvalidFile = errors.New("invalid file")
	// ErrOtherGame is returned when the map and the turn are not from the same game.
	ErrOtherGame = errors.New("the files are from different games")
	// ErrInvalidOrder is returned for orders the game would not accept.
	ErrInvalidOrder = errors.New("invalid order")
)

// Turn is what a player knows this year.
type Turn struct {
	Schema  int      `json:"schema"`
	Game    string   `json:"game"`
	Year    int      `json:"year"`
	Player  int      `json:"player"` // from 0
	Planets []Planet `json:"planets"`
	Fleets  []Fleet  `json:"fleets"`
}

// Planet is a planet of the map.
type Planet struct {
	ID    int    `json:"id"` // from 0, the game shows ID+1
	Name  string `json:"name"`
	X     int    `json:"x"`
	Y     int    `json:"y"`
	Owner *int   `json:"owner"` // nil without colonists, or when they were never seen
}

// Fleet is a fleet of the player, or one the player sees.
type Fleet struct {
	Owner  int `json:"owner"`
	Number int `json:"number"` // from 0, the game shows Number+1
	X      int `json:"x"`
	Y      int `json:"y"`
	Ships  int `json:"ships"`
}

// Load reads the map (.xy) and the turn (.m) of a player.
func Load(universe, turn []byte) (result *Turn, err error) {
	defer recoverInvalid(&err)
	mapHeader, err := header(universe, blocks.FileTypeXY, "map (.xy)")
	if err != nil {
		return nil, err
	}
	turnHeader, err := header(turn, blocks.FileTypeM, "turn (.m)")
	if err != nil {
		return nil, err
	}
	if mapHeader.GameID != turnHeader.GameID {
		return nil, ErrOtherGame
	}
	player := turnHeader.PlayerIndex()

	gs := store.New()
	// The turn completes the planets of the map, so the map comes first.
	if err := gs.AddFile("game.xy", universe); err != nil {
		return nil, fmt.Errorf("%w: map: %w", ErrInvalidFile, err)
	}
	if err := gs.AddFile(fmt.Sprintf("game.m%d", player+1), turn); err != nil {
		return nil, fmt.Errorf("%w: turn: %w", ErrInvalidFile, err)
	}

	result = &Turn{
		Schema:  Schema,
		Game:    strings.TrimRight(gs.GameName, "\x00"), // the file has a field of fixed size
		Year:    firstYear + int(gs.Turn),
		Player:  player,
		Planets: []Planet{},
		Fleets:  []Fleet{},
	}
	for _, p := range gs.AllPlanets() {
		planet := Planet{ID: p.PlanetNumber, Name: p.Name, X: p.X, Y: p.Y}
		if p.Owner >= 0 {
			owner := p.Owner
			planet.Owner = &owner
		}
		result.Planets = append(result.Planets, planet)
	}
	for _, f := range gs.AllFleets() {
		result.Fleets = append(result.Fleets, Fleet{
			Owner: f.Owner, Number: f.FleetNumber, X: f.X, Y: f.Y, Ships: f.TotalShips(),
		})
	}
	return result, nil
}

// header checks the kind of a file, whatever its name.
func header(file []byte, kind uint8, name string) (*blocks.FileHeader, error) {
	h, err := parser.FileData(file).FileHeader()
	if err != nil {
		return nil, fmt.Errorf("%w: not a %s: %w", ErrInvalidFile, name, err)
	}
	if h.FileType != kind {
		return nil, fmt.Errorf("%w: not a %s", ErrInvalidFile, name)
	}
	return h, nil
}

// recoverInvalid turns a panic into an error: the parser of houston panics on some
// damaged files, and this would stop the engine of the page for good.
func recoverInvalid(err *error) {
	if r := recover(); r != nil {
		*err = fmt.Errorf("%w: unreadable: %v", ErrInvalidFile, r)
	}
}
