package host_test

import (
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"github.com/neper-stars/stars-modernclient/engine/game"
	"github.com/neper-stars/stars-modernclient/engine/rules"
)

func TestRelations(t *testing.T) {
	p := newParty(t, "engine")
	before := p.turn(t)
	assert.Equal(t, game.Diplomacy{Relations: []game.Relationship{{Player: 1, Relation: game.Neutral}}, LongestMessage: 968}, before.Diplomacy, "two humans who never met")
	for _, relation := range []game.Relation{game.Enemy, game.Friend, game.Neutral} {
		order := game.Order{Relation: &game.Relationship{Player: 1, Relation: relation}}
		expected, err := rules.Preview(p.turn(t), []game.Order{order})
		require.NoError(t, err)
		after := p.play(t, order)
		assert.Equal(t, relation, after.Diplomacy.Relations[0].Relation)
		assert.Equal(t, expected.Relations, after.Diplomacy.Relations)
	}
}
