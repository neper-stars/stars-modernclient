package rules

import (
	"errors"
	"fmt"
	"slices"
	"strings"
	"unicode/utf8"

	"github.com/neper-stars/stars-modernclient/engine/game"
)

// CheckLetter tells whether the player can send a message. It changes nothing in their turn.
func CheckLetter(turn *game.Turn, letter game.Letter) error {
	most := turn.Diplomacy.LongestMessage
	if most == 0 {
		return errors.New("there is nobody to write to")
	}
	if length := utf8.RuneCountInString(letter.Text) + strings.Count(letter.Text, "\n"); length > most {
		return fmt.Errorf("a message of %d characters, more than %d", length, most)
	}
	if strings.TrimSpace(letter.Text) == "" {
		return errors.New("a message without text")
	}
	if to := letter.To; to != nil && *to != turn.Player &&
		!slices.ContainsFunc(turn.Diplomacy.Relations, func(r game.Relationship) bool { return r.Player == *to }) {
		return fmt.Errorf("player %d is not in the game", *to)
	}
	// Without the history of the player, the turn may have fewer messages than the one they see
	if letter.Reply != nil && *letter.Reply < 0 {
		return fmt.Errorf("no message %d to reply to", *letter.Reply)
	}
	return nil
}
