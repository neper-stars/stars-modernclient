// Package legacy reads and writes the files of the original game (.xy, .m, .x).
//
// It is the only package that uses houston, and the only one that knows about
// files: golangci-lint refuses houston elsewhere. It will be
// deleted when the games no longer use these files, so nothing else may depend
// on it but the program that reads files, cmd/wasm.
//
// Turn files hold more than what the game shows to a human: fields are copied one
// by one into the types of package game, and everything else stays hidden.
package legacy

import (
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"fmt"
	"strings"

	"github.com/neper-stars/houston/blocks"
	"github.com/neper-stars/houston/parser"
	"github.com/neper-stars/houston/store"

	"github.com/neper-stars/stars-modernclient/engine/game"
	"github.com/neper-stars/stars-modernclient/engine/rules"
)

const firstYear = 2400

var (
	// ErrInvalidFile is returned for files that cannot be read, or of another kind.
	ErrInvalidFile = errors.New("invalid file")
	// ErrOtherGame is returned when the map and the turn are not from the same game.
	ErrOtherGame = errors.New("the files are from different games")
)

// Load reads the map (.xy) and the turn (.m) of a player, and their history (.h) unless it is nil.
func Load(universe, turn, past []byte) (*game.Turn, error) {
	return load(universe, turn, func(now *blocks.FileHeader) (history, error) {
		if past == nil {
			return history{}, nil
		}
		return readHistory(universe, past, now)
	})
}

// LoadAfter reads the map (.xy) and the turn (.m) of a player. What they remember comes from their earlier turns, in
// any order, instead of a history (.h): the original client writes this file, and a server does not have it.
func LoadAfter(universe, turn []byte, earlier [][]byte) (*game.Turn, error) {
	return load(universe, turn, func(now *blocks.FileHeader) (history, error) {
		return remember(universe, earlier, now)
	})
}

// open reads the map and the turn of a player, without what they remember.
func open(universe, turn []byte) (r reader, mapHeader, turnHeader *blocks.FileHeader, err error) {
	mapHeader, err = header(universe, blocks.FileTypeXY, "map (.xy)")
	if err != nil {
		return r, nil, nil, err
	}
	turnHeader, err = header(turn, blocks.FileTypeM, "turn (.m)")
	if err != nil {
		return r, nil, nil, err
	}
	if mapHeader.GameID != turnHeader.GameID {
		return r, nil, nil, ErrOtherGame
	}
	player := turnHeader.PlayerIndex()

	gs := store.New()
	// The turn completes the planets of the map, so the map comes first.
	if err := gs.AddFile("game.xy", universe); err != nil {
		return r, nil, nil, fmt.Errorf("%w: map: %w", ErrInvalidFile, err)
	}
	if err := gs.AddFile(fmt.Sprintf("game.m%d", player+1), turn); err != nil {
		return r, nil, nil, fmt.Errorf("%w: turn: %w", ErrInvalidFile, err)
	}

	owner, ok := gs.Player(player)
	if !ok {
		return r, nil, nil, fmt.Errorf("%w: the turn has no player", ErrInvalidFile)
	}
	return reader{store: gs, player: owner}, mapHeader, turnHeader, nil
}

func load(universe, turn []byte, past func(*blocks.FileHeader) (history, error)) (result *game.Turn, err error) {
	defer recoverInvalid(&err)
	r, mapHeader, turnHeader, err := open(universe, turn)
	if err != nil {
		return nil, err
	}
	gs, player := r.store, turnHeader.PlayerIndex()
	list, err := parser.FileData(turn).BlockList()
	if err != nil {
		return nil, fmt.Errorf("%w: turn: %w", ErrInvalidFile, err)
	}
	for _, b := range list {
		if battle, ok := b.(blocks.BattleBlock); ok {
			r.battles = append(r.battles, battle)
		}
	}
	r.scores = scoresIn(list, int(turnHeader.Turn))
	places, err := parser.FileData(universe).BlockList()
	if err != nil {
		return nil, fmt.Errorf("%w: map: %w", ErrInvalidFile, err)
	}
	if r.history, err = past(turnHeader); err != nil {
		return nil, err
	}
	r.drawn = r.drawings()
	result = &game.Turn{
		Schema:          game.Schema,
		Game:            strings.TrimRight(gs.GameName, "\x00"), // the file has a field of fixed size
		Year:            firstYear + int(gs.Turn),
		Player:          player,
		Race:            r.race(),
		Players:         r.players(),
		Diplomacy:       r.diplomacy(),
		Designs:         r.drawn.ships,
		StarbaseDesigns: r.drawn.starbases,
		OtherDesigns:    r.drawn.others,
		DesignRules:     r.designRules(),
		BattlePlans:     r.battlePlans(),
		BattlePlanRules: r.battlePlanRules(),
		Planets:         r.planets(),
		Fleets:          r.fleets(),
		Minefields:      []game.Minefield{},
		Packets:         []game.Packet{},
		Salvages:        []game.Salvage{},
		Jettisoned:      []game.Jettisoned{},
		Wormholes:       []game.Wormhole{},
		Traders:         []game.Trader{},
		Scanners:        r.scanners(),
		Battles:         r.battlesReport(),
		Scores:          r.scoresReport(),
		Victory:         victory(places),
		Rules:           r.rules(places),

		Research:     r.research(),
		Colonies:     r.colonies(),
		Technologies: r.technologies(),
	}
	r.objects(result)
	rules.Forecast(result)
	result.Messages = r.messages(result.Planets)
	result.ID = identifier(mapHeader.GameID, result.Planets)
	return result, nil
}

// identifier completes the number that the original gives to a game: it is the clock of the computer
// in milliseconds since its start, and two games created together have the same. The planets never move.
func identifier(number uint32, planets []game.Planet) string {
	hash := sha256.New()
	_, _ = fmt.Fprintln(hash, number)
	for _, p := range planets {
		_, _ = fmt.Fprintln(hash, p.ID, p.X, p.Y)
	}
	return hex.EncodeToString(hash.Sum(nil)[:8])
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

// recoverInvalid turns a panic into an error: houston returns errors for damaged files, but what
// it accepts may still surprise us, and a panic would stop the engine of the page for good.
func recoverInvalid(err *error) {
	if r := recover(); r != nil {
		*err = fmt.Errorf("%w: unreadable: %v", ErrInvalidFile, r)
	}
}
