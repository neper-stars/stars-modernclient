package legacy

import (
	"slices"

	"github.com/neper-stars/houston/blocks"
	"github.com/neper-stars/houston/data"
	"github.com/neper-stars/houston/store"

	"github.com/neper-stars/stars-modernclient/engine/game"
)

// The messages that the original makes itself when it opens a turn (FLoadGame and FReadPlanet in file.c).
// One more is missing, about the starbases that will complete their queue this year: it needs a forecast.
const (
	messageOccupied       = 0xAA
	messageNotHabitable   = 0xAB
	messageHabitable      = 0xAC
	messageUnknown        = 0xAD
	messageTerraformable  = 0xAE
	messagePacketDanger   = 0x151
	messageOneBattle      = 0x153
	messageBattles        = 0x154
	messageTerraformValue = 0x15D
)

// theyAre is the form of the name of a player: "the Humanoids".
const theyAre = 0x30

func (r reader) messages() []game.Message {
	list := []game.Message{}
	add := func(all ...blocks.TurnMessage) {
		for _, m := range all {
			list = append(list, game.Message{
				Text: r.store.TurnMessageText(m, r.player.PlayerNumber), Goto: r.gotoTarget(m),
				Filtered: r.history.filter != nil && r.history.filter.IsFiltered(m.ID),
			})
		}
	}
	switch n := len(r.battles); {
	case n == 1:
		add(blocks.TurnMessage{ID: messageOneBattle, Goto: blocks.MessageGotoBattleReport})
	case n > 1:
		add(blocks.TurnMessage{ID: messageBattles, Goto: blocks.MessageGotoBattleReport, Params: []int{n}})
	}
	for _, e := range r.store.AllEvents() {
		add(e.TurnMessages...)
	}
	add(r.discoveries()...)
	add(r.dangers()...)
	for _, m := range r.store.AllMessages() {
		from := m.SenderId
		message := game.Message{Text: m.Message, From: &from}
		if !m.IsBroadcast() {
			to := m.ReceiverId - 1
			message.To = &to
		}
		list = append(list, message)
	}
	return list
}

// gotoTarget is nil when the message is about nothing on the map, or about something that is gone.
func (r reader) gotoTarget(m blocks.TurnMessage) *game.Goto {
	if id, ok := m.GotoPlanet(); ok {
		if _, known := r.store.Planet(id); known {
			return &game.Goto{Kind: game.GotoPlanet, Number: id}
		}
		return nil
	}
	if owner, number, ok := m.GotoFleet(); ok {
		if _, known := r.store.Fleet(owner, number); known {
			return &game.Goto{Kind: game.GotoFleet, Owner: owner, Number: number}
		}
		return nil
	}
	if id, ok := m.GotoBattle(); ok {
		for _, b := range r.battles {
			if b.BattleID == id {
				return &game.Goto{Kind: game.GotoPlace, Point: game.Point{X: b.X, Y: b.Y}}
			}
		}
		return nil
	}
	if m.Goto == blocks.MessageGotoObject && len(m.Params) > 0 {
		number, owner, kind := m.Params[0]&(1<<fleetNumberBits-1), m.Params[0]>>fleetNumberBits&0xF, m.Params[0]>>(fleetNumberBits+4)&0x7
		if o, ok := r.store.Object(kind, owner, number); ok {
			return &game.Goto{Kind: game.GotoPlace, Point: game.Point{X: o.X, Y: o.Y}}
		}
	}
	return nil
}

// discoveries are about the planets that the player sees for the first time.
func (r reader) discoveries() []blocks.TurnMessage {
	list := []blocks.TurnMessage{}
	planets := slices.Clone(r.store.AllPlanets()) // the list belongs to the store
	slices.SortFunc(planets, func(a, b *store.PlanetEntity) int { return a.PlanetNumber - b.PlanetNumber })
	for _, p := range planets {
		block := planetBlock(p)
		if block == nil || r.mine(p.Owner) {
			continue
		}
		if old := r.history.planets[p.PlanetNumber]; old != nil && (!old.FirstYear || planetBlock(old).Turn != int(r.store.Turn)) {
			continue
		}
		list = append(list, r.discovery(p))
	}
	return list
}

func (r reader) discovery(p *store.PlanetEntity) blocks.TurnMessage {
	id := p.PlanetNumber
	message := func(kind int, params ...int) blocks.TurnMessage {
		return blocks.TurnMessage{ID: kind, Goto: id, Params: params}
	}
	if p.Owner >= 0 {
		return message(messageOccupied, id, p.Owner|theyAre)
	}
	if !p.CanSeeEnvironment() {
		return message(messageUnknown, id)
	}
	best := p.TerraformedHabitabilityValue(r.store, r.player)
	if r.player.PRT == blocks.PRTClaimAdjuster {
		return message(messageTerraformValue, id, best)
	}
	growth := r.player.GrowthRate
	if r.player.PRT == blocks.PRTHyperExpansion {
		growth *= 2
	}
	switch value := p.HabitabilityValue(r.store, r.player); {
	case value > 0:
		return message(messageHabitable, growth*value, id)
	case best > 0:
		return message(messageTerraformable, growth*best, id)
	default:
		return message(messageNotHabitable, -10*value, id)
	}
}

// dangers are about the packets that go to a planet of the player, too fast for its mass driver.
func (r reader) dangers() []blocks.TurnMessage {
	list := []blocks.TurnMessage{}
	for _, o := range r.store.AllObjects() {
		if !o.IsPacket() {
			continue
		}
		p, ok := r.store.Planet(o.DestinationPlanetID)
		if !ok || !r.mine(p.Owner) || r.safeWarp(p) >= o.PacketWarp {
			continue
		}
		object := o.ObjectType<<(fleetNumberBits+4) | o.Owner<<fleetNumberBits | o.Number
		list = append(list, blocks.TurnMessage{ID: messagePacketDanger, Goto: blocks.MessageGotoObject, Params: []int{object, p.PlanetNumber}})
	}
	return list
}

// safeWarp is the speed of the packets that a planet can catch: that of its best mass driver, and one more with two.
func (r reader) safeWarp(p *store.PlanetEntity) int {
	if !p.HasStarbase {
		return 0
	}
	d, ok := r.store.StarbaseDesign(p.Owner, p.StarbaseDesign)
	if !ok {
		return 0
	}
	best, drivers := 0, 0
	for _, item := range d.ItemsByCategory(blocks.ItemCategoryOrbital) {
		part, ok := data.Orbitals[item.ItemID]
		if !ok || !part.IsMassDriver {
			continue
		}
		switch {
		case part.WarpSpeed > best:
			best, drivers = part.WarpSpeed, 1
		case part.WarpSpeed == best:
			drivers++
		}
	}
	if drivers > 1 {
		best++
	}
	return best
}
