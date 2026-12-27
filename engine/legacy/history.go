package legacy

import (
	"fmt"

	"github.com/neper-stars/houston/blocks"
	"github.com/neper-stars/houston/parser"
	"github.com/neper-stars/houston/store"

	"github.com/neper-stars/stars-modernclient/engine/game"
)

// history is what a player remembers from the earlier years: the turn only has what is seen this year.
type history struct {
	planets map[int]*store.PlanetEntity
	players []*store.PlayerEntity
	filter  *blocks.MessagesFilterBlock // of the messages, nil without
	scores  []yearScore
}

// readHistory reads the history (.h) that goes with a turn: the one that the original wrote when the player
// closed the year before, or the same year.
func readHistory(universe, file []byte, turn *blocks.FileHeader) (history, error) {
	h, err := header(file, blocks.FileTypeH, "history (.h)")
	if err != nil {
		return history{}, err
	}
	switch {
	case h.GameID != turn.GameID:
		return history{}, ErrOtherGame
	case h.PlayerIndex() != turn.PlayerIndex():
		return history{}, fmt.Errorf("%w: the history (.h) belongs to another player", ErrInvalidFile)
	case h.Turn > turn.Turn:
		return history{}, fmt.Errorf("%w: the history (.h) is more recent than the turn", ErrInvalidFile)
	}
	gs := store.New()
	if err := gs.AddFile("game.xy", universe); err != nil { // the places and the names of the planets
		return history{}, fmt.Errorf("%w: map: %w", ErrInvalidFile, err)
	}
	if err := gs.AddFile(fmt.Sprintf("game.h%d", h.PlayerIndex()+1), file); err != nil {
		return history{}, fmt.Errorf("%w: history: %w", ErrInvalidFile, err)
	}
	past := history{planets: map[int]*store.PlanetEntity{}, players: gs.AllPlayers()}
	list, err := parser.FileData(file).BlockList()
	if err != nil {
		return history{}, fmt.Errorf("%w: history: %w", ErrInvalidFile, err)
	}
	past.scores = scoresIn(list, int(h.Turn))
	for _, b := range list {
		if filter, ok := b.(blocks.MessagesFilterBlock); ok {
			past.filter = &filter
		}
	}
	for _, p := range gs.AllPlanets() {
		if planetBlock(p) == nil {
			continue
		}
		if p.Owner == h.PlayerIndex() {
			p.Owner = -1 // the turn has the planets that the player still owns
		}
		if p.Owner < 0 {
			p.HasStarbase = false
		}
		past.planets[p.PlanetNumber] = p
	}
	return past, nil
}

// report is the last thing that the player learned of a planet, and its year. The year is nil when they never
// saw it. As FReadPlanet in file.c of the original: this year completes the history, so what was seen
// long ago stays when this year tells less, for example only the owner.
func (r reader) report(p *store.PlanetEntity) (*store.PlanetEntity, *int) {
	old := r.history.planets[p.PlanetNumber]
	if planetBlock(p) == nil {
		if old == nil {
			return p, nil
		}
		year := firstYear + planetBlock(old).Turn
		return old, &year
	}
	year := firstYear + int(p.Meta().Turn) // not always this year: a turn has the years that the player missed
	if old == nil || p.CanSeeEnvironment() || !old.CanSeeEnvironment() {
		return p, &year
	}
	merged := *old
	merged.Owner, merged.HasStarbase, merged.IsHomeworld = p.Owner, p.HasStarbase, p.IsHomeworld
	return &merged, &year
}

// formerPlayers are those that the player met, and does not see this year.
func (r reader) formerPlayers(present []game.Player) []game.Player {
	known := map[int]bool{}
	for _, p := range present {
		known[p.ID] = true
	}
	list := []game.Player{}
	for _, p := range r.history.players {
		if !known[p.PlayerNumber] {
			list = append(list, game.Player{ID: p.PlayerNumber, Name: p.NamePlural, Relation: r.relation(p.PlayerNumber)})
		}
	}
	return list
}
