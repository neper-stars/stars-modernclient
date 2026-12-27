package rules

import (
	"errors"
	"fmt"
	"slices"

	"github.com/neper-stars/stars-modernclient/engine/game"
)

var errRelationsFixed = errors.New("relations never change in a game without other humans")

// ChangeRelation changes the relations of the diplomacy, that must be a copy.
func ChangeRelation(diplomacy *game.Diplomacy, wanted game.Relationship) error {
	if diplomacy.Fixed {
		return errRelationsFixed
	}
	if !slices.Contains([]game.Relation{game.Friend, game.Neutral, game.Enemy}, wanted.Relation) {
		return fmt.Errorf("unknown relation %q", wanted.Relation)
	}
	i := slices.IndexFunc(diplomacy.Relations, func(r game.Relationship) bool { return r.Player == wanted.Player })
	if i < 0 {
		return fmt.Errorf("player %d is not another player of the game", wanted.Player)
	}
	diplomacy.Relations[i] = wanted
	return nil
}
