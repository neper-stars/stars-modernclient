package rules_test

import (
	"strings"
	"testing"

	"github.com/stretchr/testify/require"

	"github.com/neper-stars/stars-modernclient/engine/game"
	"github.com/neper-stars/stars-modernclient/engine/rules"
)

func TestCheckLetter(t *testing.T) {
	turn := &game.Turn{Player: 1, Diplomacy: game.Diplomacy{LongestMessage: 10, Relations: []game.Relationship{{Player: 0}}}}
	number := func(n int) *int { return &n }
	for name, letter := range map[string]game.Letter{
		"to everybody": {Text: "Hello"}, "to somebody": {Text: "Hello", To: number(0)}, "to oneself": {Text: "Hello", To: number(1)},
		"reply": {Text: "Hello", Reply: number(2)}, "long": {Text: "éééé\néééé"},
	} {
		require.NoError(t, rules.CheckLetter(turn, letter), name)
	}
	for name, letter := range map[string]game.Letter{
		"nothing": {}, "spaces": {Text: " \n"}, "nobody": {Text: "Hello", To: number(2)}, "reply to nothing": {Text: "Hello", Reply: number(-1)},
		"too long": {Text: strings.Repeat("a", 11)}, "too long with its lines": {Text: "aaaaa\naaaa"},
	} {
		require.Error(t, rules.CheckLetter(turn, letter), name)
	}
	turn.Diplomacy.LongestMessage = 0
	require.Error(t, rules.CheckLetter(turn, game.Letter{Text: "Hello"}), "alone")
}
