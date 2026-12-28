package legacy

import (
	"strings"

	"github.com/neper-stars/houston/orders"

	"github.com/neper-stars/stars-modernclient/engine/game"
	"github.com/neper-stars/stars-modernclient/engine/rules"
)

// The files have the ends of lines of Windows.
const endOfLine = "\r\n"

// letter writes a message to other players. Characters that the files do not have become question marks.
func (c *compiler) letter(l *game.Letter) error {
	turn := &game.Turn{Player: c.player.PlayerNumber, Diplomacy: c.toOthers}
	if err := rules.CheckLetter(turn, *l); err != nil {
		return err
	}
	to, reply := orders.Everybody, 0
	if l.To != nil {
		to = *l.To
	}
	if l.Reply != nil {
		reply = *l.Reply
	}
	return c.file.SendMessage(to, reply, strings.ReplaceAll(l.Text, "\n", endOfLine))
}
