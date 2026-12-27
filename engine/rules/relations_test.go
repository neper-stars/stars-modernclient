package rules_test

import (
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"github.com/neper-stars/stars-modernclient/engine/game"
	"github.com/neper-stars/stars-modernclient/engine/rules"
)

func TestRelations(t *testing.T) {
	turn := &game.Turn{Diplomacy: game.Diplomacy{Relations: []game.Relationship{{Player: 0, Relation: game.Neutral}, {Player: 2, Relation: game.Enemy}}}}
	order := func(player int, relation game.Relation) []game.Order {
		return []game.Order{{Relation: &game.Relationship{Player: player, Relation: relation}}}
	}

	changes, err := rules.Preview(turn, order(2, game.Friend))
	require.NoError(t, err)
	assert.Equal(t, []game.Relationship{{Player: 0, Relation: game.Neutral}, {Player: 2, Relation: game.Friend}}, changes.Relations)
	assert.Equal(t, game.Enemy, turn.Diplomacy.Relations[1].Relation, "the turn stays as it is")

	for name, wrong := range map[string][]game.Order{
		"the player": order(1, game.Friend), "nobody": order(3, game.Friend), "unknown": order(2, "ally"), "self": order(2, "self"),
	} {
		_, err := rules.Preview(turn, wrong)
		assert.ErrorIs(t, err, game.ErrInvalidOrder, name)
	}
	turn.Diplomacy.Fixed = true
	_, err = rules.Preview(turn, order(2, game.Friend))
	assert.ErrorIs(t, err, game.ErrInvalidOrder)
}
