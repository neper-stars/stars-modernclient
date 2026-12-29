package legacy

import (
	"slices"
	"strings"

	"github.com/neper-stars/houston/blocks"
	"github.com/neper-stars/houston/data"
	"github.com/neper-stars/houston/store"

	"github.com/neper-stars/stars-modernclient/engine/game"
)

// The messages that the original makes itself when it opens a turn (FLoadGame and FReadPlanet in file.c).
const (
	messageOccupied       = 0xAA
	messageNotHabitable   = 0xAB
	messageHabitable      = 0xAC
	messageUnknown        = 0xAD
	messageTerraformable  = 0xAE
	messagePacketDanger   = 0x151
	messageLastItem       = 0x152
	messageOneBattle      = 0x153
	messageBattles        = 0x154
	messageTerraformValue = 0x15D
)

// theyAre is the form of the name of a player: "the Humanoids".
const theyAre = 0x30

// filteredTogether are the first and the last of the messages that the original filters together
// (SetFilteringGroups in msg.c).
var filteredTogether = [][2]int{
	{0x2B, 0x2E},                                                                       // loaded or beamed
	{0x2F, 0x30},                                                                       // ships built
	{0x35, 0x36},                                                                       // factories
	{0x37, 0x38},                                                                       // mines
	{0x39, 0x3A},                                                                       // defenses
	{0x42, 0x43}, {0x44, 0x45}, {0x46, 0x47}, {0x48, 0x49}, {0x4A, 0x4B}, {0x4C, 0x4D}, // transfers between players
	{0x60, 0x64}, {0x6A, 0x6E}, // bombings, by us and by others
	{0x79, 0x7A}, // loaded from a fleet
	{0x91, 0xA8}, // battles
}

func topic(id int) int {
	for _, group := range filteredTogether {
		if id >= group[0] && id <= group[1] {
			return group[0]
		}
	}
	return id
}

// messages need the forecasts of the planets.
func (r reader) messages(planets []game.Planet) []game.Message {
	list := []game.Message{}
	add := func(all ...blocks.TurnMessage) {
		for _, m := range all {
			list = append(list, game.Message{
				Text: r.store.TurnMessageText(m, r.player.PlayerNumber), Goto: r.gotoTarget(m), Topic: topic(m.ID),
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
	add(r.lastItems(planets)...)
	for _, m := range r.store.AllMessages() {
		from := m.SenderId
		message := game.Message{Text: strings.ReplaceAll(m.Message, endOfLine, "\n"), From: &from}
		if !m.IsBroadcast() {
			to := m.ReceiverId - 1
			message.To = &to
		}
		list = append(list, message)
	}
	return list
}

// atPlanet replaces the X of a place in a message, and Y is then the number of a planet.
const atPlanet = -1

// aboutProduction are the messages that lead to the production of a planet (GotoMsg in msgui.c): its queue is empty, or it
// has all the mines, factories or defenses that it can.
var aboutProduction = []int{0x3E, 0x3F, 0xAF, 0xB0, 0xB1, 0xB2, 0xB3, 0xB4}

// gotoPages are the parts of the interface that messages lead to.
var gotoPages = map[int]game.GotoKind{
	blocks.MessageGotoBattleReport: game.GotoBattles, blocks.MessageGotoScore: game.GotoScores, blocks.MessageGotoResearch: game.GotoResearch,
	blocks.MessageGotoShipDesign: game.GotoDesigns, blocks.MessageGotoRelations: game.GotoRelations,
}

// gotoTarget is nil when the message is about nothing on the map, or about something that is gone.
func (r reader) gotoTarget(m blocks.TurnMessage) *game.Goto {
	if id, ok := m.GotoPlanet(); ok {
		if p, known := r.store.Planet(id); known {
			if r.mine(p.Owner) && slices.Contains(aboutProduction, m.ID) {
				return &game.Goto{Kind: game.GotoProduction, Number: id}
			}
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
	// The message tells the place itself, as the player may have no recording of the battle.
	if id, ok := m.GotoBattle(); ok && len(m.Params) > 1 {
		place := game.Point{X: m.Params[0], Y: m.Params[1]}
		if m.Params[0] == atPlanet {
			p, known := r.store.Planet(m.Params[1])
			if !known {
				return nil
			}
			place = game.Point{X: p.X, Y: p.Y}
		}
		return &game.Goto{Kind: game.GotoBattle, Number: id, Point: place}
	}
	if kind, ok := gotoPages[m.Goto]; ok {
		if kind == game.GotoRelations && r.diplomacy().Fixed {
			return nil
		}
		return &game.Goto{Kind: kind}
	}
	if kind, item, ok := m.GotoPart(); ok {
		return r.gotoTechnology(kind, item)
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
	for _, p := range r.sortedPlanets() {
		block := planetBlock(p)
		if block == nil || r.mine(p.Owner) {
			continue
		}
		if old := r.history.planets[p.PlanetNumber]; old != nil && (!old.FirstYear || r.history.seen[p.PlanetNumber] != int(r.store.Turn)) {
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

// lastItems are about the starbases that will have nothing left to build after this year.
func (r reader) lastItems(planets []game.Planet) []blocks.TurnMessage {
	list := []blocks.TurnMessage{}
	queues := map[int][]game.Production{}
	for _, p := range planets {
		if p.Economy != nil {
			queues[p.ID] = p.Economy.Queue
		}
	}
	for _, p := range r.sortedPlanets() {
		if !r.mine(p.Owner) || !p.HasStarbase {
			continue
		}
		if d, ok := r.store.StarbaseDesign(p.Owner, p.StarbaseDesign); !ok || d.HullId == data.HullOrbitalFort {
			continue
		}
		last := false
		for _, item := range queues[p.PlanetNumber] {
			if item.Last > 1 {
				last = false
				break
			}
			last = last || item.Last == 1 && !item.Auto
		}
		if last {
			list = append(list, blocks.TurnMessage{ID: messageLastItem, Goto: p.PlanetNumber, Params: []int{p.PlanetNumber}})
		}
	}
	return list
}

// sortedPlanets are in the order of the original.
func (r reader) sortedPlanets() []*store.PlanetEntity {
	planets := slices.Clone(r.store.AllPlanets()) // the list belongs to the store
	slices.SortFunc(planets, func(a, b *store.PlanetEntity) int { return a.PlanetNumber - b.PlanetNumber })
	return planets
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
