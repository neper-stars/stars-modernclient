package host_test

import (
	"strings"
	"testing"

	"github.com/stretchr/testify/assert"

	"github.com/neper-stars/stars-modernclient/engine/game"
)

// The messages that the players write to each other arrive as they were written.
func TestLetters(t *testing.T) {
	p := newParty(t, "engine")
	other := 1
	long := strings.Repeat("Zürich, 50 € ~ ", 64)
	write := func(to *int, text string) game.Order { return game.Order{Message: &game.Letter{To: to, Text: text}} }
	letters := func(player int) []game.Message {
		list := []game.Message{}
		for _, m := range p.turnOf(t, player).Messages {
			if m.From != nil {
				list = append(list, m)
			}
		}
		return list
	}
	assert.Empty(t, letters(me))
	p.give(t, other, []game.Order{write(to(me), "Peace?")})
	after := p.play(t,
		write(nil, "Hello everybody.\nThis is\n\nthe end"), write(&other, "###"), write(&other, long), write(to(me), "Note: build more"),
		game.Order{Relation: &game.Relationship{Player: other, Relation: game.Friend}},
	)
	assert.Equal(t, game.Friend, after.Diplomacy.Relations[0].Relation, "the other orders are done too")
	assert.ElementsMatch(t, []game.Message{
		{From: to(me), Text: "Hello everybody.\nThis is\n\nthe end"}, {From: to(me), To: &other, Text: "###"}, {From: to(me), To: &other, Text: long},
	}, letters(other))
	received := letters(me)
	assert.ElementsMatch(t, []game.Message{{From: &other, To: to(me), Text: "Peace?"}, {From: to(me), To: to(me), Text: "Note: build more"}}, received)

	reply := len(after.Messages) - 1
	p.give(t, other, nil) // else their turn keeps the messages of both years
	p.play(t, game.Order{Message: &game.Letter{To: &other, Reply: &reply, Text: "Yes 星"}})
	assert.Equal(t, []game.Message{{From: to(me), To: &other, Text: "Yes ?"}}, letters(other), "the files do not have all the characters")
	assert.Empty(t, letters(me))
}
