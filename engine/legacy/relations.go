package legacy

import (
	"slices"

	"github.com/neper-stars/houston/blocks"
	"github.com/neper-stars/houston/data"
	"github.com/neper-stars/houston/orders"

	"github.com/neper-stars/stars-modernclient/engine/game"
	"github.com/neper-stars/stars-modernclient/engine/rules"
)

// relations are in the order of their numbers in the files.
var relations = []game.Relation{
	blocks.StoredRelationNeutral: game.Neutral, blocks.StoredRelationFriend: game.Friend, blocks.StoredRelationEnemy: game.Enemy,
}

// diplomacy has all the players of the game: the original shows them even when the player never met them.
func (r reader) diplomacy() game.Diplomacy {
	d := game.Diplomacy{Relations: []game.Relationship{}, Fixed: r.store.HasGameSetting(data.GameSettingSinglePlayer)}
	if !d.Fixed {
		d.LongestMessage = orders.MaxMessage
	}
	for id := range int(r.store.PlayerCount) {
		if !r.mine(id) {
			d.Relations = append(d.Relations, game.Relationship{Player: id, Relation: relations[r.player.GetRelationTo(id)]})
		}
	}
	return d
}

// relation writes all the relations each time, like the original.
func (c *compiler) relation(wanted *game.Relationship) error {
	if err := rules.ChangeRelation(&c.toOthers, *wanted); err != nil {
		return err
	}
	all := make([]int, c.store.PlayerCount)
	for _, r := range c.toOthers.Relations {
		all[r.Player] = slices.Index(relations, r.Relation)
	}
	return c.file.Relations(all)
}
