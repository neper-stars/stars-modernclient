package legacy

import (
	"cmp"
	"math"
	"slices"

	"github.com/neper-stars/houston/blocks"
	"github.com/neper-stars/houston/store"

	"github.com/neper-stars/stars-modernclient/engine/game"
)

// slowestPacket is the lowest warp of a packet. The files count from it.
const slowestPacket = 5

// reader copies what the player may know from the store of houston. The list of
// what the game shows comes from FAIRPLAY.md of stars-bot.
type reader struct {
	store  *store.GameStore
	player *store.PlayerEntity
}

func (r reader) mine(owner int) bool { return owner == r.player.PlayerNumber }

func (r reader) players() []game.Player {
	list := []game.Player{}
	for _, p := range r.store.AllPlayers() {
		list = append(list, game.Player{ID: p.PlayerNumber, Name: p.NamePlural, Relation: r.relation(p.PlayerNumber)})
	}
	slices.SortFunc(list, func(a, b game.Player) int { return cmp.Compare(a.ID, b.ID) })
	return list
}

func (r reader) relation(player int) game.Relation {
	if r.mine(player) {
		return game.Self
	}
	switch r.player.GetRelationTo(player) {
	case blocks.StoredRelationFriend:
		return game.Friend
	case blocks.StoredRelationEnemy:
		return game.Enemy
	default:
		return game.Neutral
	}
}

func (r reader) race() game.Race {
	hab := r.player.Hab
	race := game.Race{TerraformsAtOnce: r.player.PRT == blocks.PRTClaimAdjuster}
	if !hab.IsGravityImmune() {
		race.Gravity = &game.Range{Low: hab.GravityLow, High: hab.GravityHigh}
	}
	if !hab.IsTemperatureImmune() {
		race.Temperature = &game.Range{Low: hab.TemperatureLow, High: hab.TemperatureHigh}
	}
	if !hab.IsRadiationImmune() {
		race.Radiation = &game.Range{Low: hab.RadiationLow, High: hab.RadiationHigh}
	}
	return race
}

func (r reader) planets() []game.Planet {
	list := []game.Planet{}
	for _, p := range r.store.AllPlanets() {
		list = append(list, r.planet(p))
	}
	slices.SortFunc(list, func(a, b game.Planet) int { return cmp.Compare(a.ID, b.ID) })
	return list
}

func (r reader) planet(p *store.PlanetEntity) game.Planet {
	planet := game.Planet{
		Point: game.Point{X: p.X, Y: p.Y}, ID: p.PlanetNumber, Name: p.Name,
		Homeworld: p.IsHomeworld, Starbase: p.HasStarbase,
	}
	block := planetBlock(p)
	if p.Owner >= 0 {
		owner := p.Owner
		planet.Owner = &owner
	}
	if p.CanSeeEnvironment() {
		value := p.HabitabilityValue(r.store, r.player)
		planet.Value = &value
		planet.Terraformed = &game.Terraformed{
			Value: p.TerraformedHabitabilityValue(r.store, r.player), Environment: environment(p.TerraformedEnvironment(r.player)),
		}
		present := environment(p.Environment())
		planet.Environment = &present
		planet.Concentration = &game.Minerals{Ironium: p.IroniumConc, Boranium: p.BoraniumConc, Germanium: p.GermaniumConc}
	}
	if block != nil && block.HasSurfaceMinerals {
		planet.Surface = &game.Minerals{Ironium: int(p.Ironium), Boranium: int(p.Boranium), Germanium: int(p.Germanium)}
	}
	switch {
	case r.mine(p.Owner):
		planet.Population = int(p.Population)
		planet.Installations = &game.Installations{Mines: p.Mines, Factories: p.Factories, Defenses: p.Defenses}
	case block != nil && p.Owner >= 0:
		planet.Population = block.PopEstimate
	}
	return planet
}

func environment(e store.Environment) game.Environment {
	return game.Environment{Gravity: e.Gravity, Temperature: e.Temperature, Radiation: e.Radiation}
}

// planetBlock returns nil when the planet is only known from the map.
func planetBlock(p *store.PlanetEntity) *blocks.PartialPlanetBlock {
	for _, b := range p.RawBlocks() {
		if block, ok := b.(blocks.PartialPlanetBlock); ok {
			return &block
		}
	}
	return nil
}

func (r reader) fleets() []game.Fleet {
	list := []game.Fleet{}
	for _, f := range r.store.AllFleets() {
		fleet := game.Fleet{
			Point: game.Point{X: f.X, Y: f.Y}, Owner: f.Owner, Number: f.FleetNumber,
			Name: f.Name(), Ships: f.TotalShips(), Composition: r.composition(f), Route: []game.Waypoint{},
		}
		if r.mine(f.Owner) {
			fleet.Busy = busy(f)
			for i, w := range f.Waypoints {
				if i > 0 { // the first one is where the fleet is
					fleet.Route = append(fleet.Route, game.Waypoint{Point: game.Point{X: w.X, Y: w.Y}, Warp: w.Warp})
				}
			}
		} else {
			fleet.Seen = &game.SeenFleet{Mass: int(f.Mass), Warp: f.Warp}
			if f.Warp > 0 { // the direction has no meaning otherwise
				fleet.Seen.Course = course(f.DeltaX, f.DeltaY)
			}
		}
		if r.mine(f.Owner) || f.Meta().Quality >= store.QualityPickPocket {
			c := f.GetCargo()
			fleet.Cargo = &game.Cargo{
				Minerals:  game.Minerals{Ironium: int(c.Ironium), Boranium: int(c.Boranium), Germanium: int(c.Germanium)},
				Colonists: int(c.Population), Fuel: int(c.Fuel),
			}
		}
		list = append(list, fleet)
	}
	slices.SortFunc(list, func(a, b game.Fleet) int {
		return cmp.Or(cmp.Compare(a.Owner, b.Owner), cmp.Compare(a.Number, b.Number))
	})
	return list
}

// course returns nil for something that does not move.
func course(dx, dy int) *game.Course {
	distance := math.Hypot(float64(dx), float64(dy))
	if distance == 0 {
		return nil
	}
	return &game.Course{X: float64(dx) / distance, Y: float64(dy) / distance}
}

// objects fills the lists of what is in space besides planets and fleets.
func (r reader) objects(turn *game.Turn) {
	all := slices.Clone(r.store.AllObjects()) // the list belongs to the store
	slices.SortFunc(all, func(a, b *store.ObjectEntity) int {
		return cmp.Or(cmp.Compare(a.Owner, b.Owner), cmp.Compare(a.Number, b.Number))
	})
	for _, o := range all {
		place := game.Point{X: o.X, Y: o.Y}
		switch {
		case o.IsMinefield():
			turn.Minefields = append(turn.Minefields, game.Minefield{
				Point: place, Owner: o.Owner, Radius: int(math.Sqrt(float64(o.MineCount))),
			})
		case o.ObjectType == store.ObjectTypePacket:
			minerals := game.Minerals{Ironium: o.Ironium, Boranium: o.Boranium, Germanium: o.Germanium}
			if warp, destination := flight(o); warp > 0 {
				turn.Packets = append(turn.Packets, game.Packet{
					Point: place, Owner: o.Owner, Warp: warp, Destination: destination, Minerals: minerals,
				})
			} else {
				turn.Salvages = append(turn.Salvages, game.Salvage{Point: place, Owner: o.Owner, Minerals: minerals})
			}
		case o.IsWormhole():
			turn.Wormholes = append(turn.Wormholes, game.Wormhole{Point: place, Destination: r.destination(o, all)})
		case o.IsTrader():
			// The game shows a course, but not where the trader stops
			turn.Traders = append(turn.Traders, game.Trader{Point: place, Warp: o.Warp, Course: course(o.XDest-o.X, o.YDest-o.Y)})
		}
	}
}

// flight reads the speed and the destination of a packet. The speed is 0 for salvage, that is a packet
// that does not move.
//
// They are bits of a word (THPACK in structs.h of the original): 10 for the planet, 4 for the speed. Houston
// takes the planet for 8 bits, and those to the planets 255, 511 and 767 for salvage, so the word is made again
// from its two bytes (request H7).
func flight(o *store.ObjectEntity) (warp, destination int) {
	low, high := o.DestinationPlanetID, o.PacketSpeed
	if o.IsSalvage {
		low, high = 0xFF, o.SalvageSourceFlags<<4|o.SourceFleetID
	}
	word := high<<8 | low
	if speed := word >> 10 & 0xF; speed > 0 {
		warp = speed + slowestPacket - 1
	}
	return warp, word & 0x3FF
}

// destination is nil until the player went through the wormhole: the game shows
// "Unknown", but the file always has it.
func (r reader) destination(hole *store.ObjectEntity, all []*store.ObjectEntity) *game.Point {
	if hole.BeenThroughBits&(1<<r.player.PlayerNumber) == 0 {
		return nil
	}
	for _, o := range all {
		if o.IsWormhole() && o.WormholeId == hole.TargetId {
			return &game.Point{X: o.X, Y: o.Y}
		}
	}
	return nil
}

// scanners has one entry for each place, with the best ranges.
func (r reader) scanners() []game.Scanner {
	best := map[game.Point]game.Scanner{}
	add := func(x, y, normal, penetrating int) {
		place := game.Point{X: x, Y: y}
		s := best[place]
		s.Point = place
		s.Range, s.Penetrating = max(s.Range, normal), max(s.Penetrating, penetrating)
		if s.Range > 0 || s.Penetrating > 0 {
			best[place] = s
		}
	}
	for _, p := range r.store.PlanetsByOwner(r.player.PlayerNumber) {
		normal, penetrating := p.GetScannerRanges(r.store)
		add(p.X, p.Y, normal, penetrating)
	}
	for _, f := range r.store.FleetsByOwner(r.player.PlayerNumber) {
		normal, penetrating := f.GetScannerRanges(r.store)
		add(f.X, f.Y, normal, penetrating)
	}
	if r.player.PRT == blocks.PRTPacketPhysics {
		for _, o := range r.store.AllObjects() {
			if o.ObjectType != store.ObjectTypePacket || !r.mine(o.Owner) {
				continue
			}
			warp, _ := flight(o) // 0 for salvage, that sees nothing
			add(o.X, o.Y, warp*warp, warp*warp)
		}
	}
	list := []game.Scanner{}
	for _, s := range best {
		list = append(list, s)
	}
	slices.SortFunc(list, func(a, b game.Scanner) int { return cmp.Or(cmp.Compare(a.X, b.X), cmp.Compare(a.Y, b.Y)) })
	return list
}
