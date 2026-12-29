package legacy

import (
	"cmp"
	"math"
	"slices"
	"strings"

	"github.com/neper-stars/houston/blocks"
	"github.com/neper-stars/houston/store"

	"github.com/neper-stars/stars-modernclient/engine/game"
	"github.com/neper-stars/stars-modernclient/engine/rules"
)

// reader copies what the player may know from the store of houston. The list of
// what the game shows comes from FAIRPLAY.md of stars-bot.
type reader struct {
	store   *store.GameStore
	player  *store.PlayerEntity
	history history
	battles []blocks.BattleBlock
	scores  []yearScore
	drawn   drawings
}

func (r reader) mine(owner int) bool { return owner == r.player.PlayerNumber }

func (r reader) players() []game.Player {
	list := []game.Player{}
	for _, p := range r.store.AllPlayers() {
		list = append(list, game.Player{ID: p.PlayerNumber, Name: plural(p.NameSingular, p.NamePlural), Singular: strings.TrimSpace(p.NameSingular), Dead: isDead(p)})
	}
	list = append(list, r.formerPlayers(list)...)
	slices.SortFunc(list, func(a, b game.Player) int { return cmp.Compare(a.ID, b.ID) })
	return list
}

// plural completes the name of the races that do not have it, as the original does.
func plural(singular, given string) string {
	singular, given = strings.TrimSpace(singular), strings.TrimSpace(given)
	if given != "" || singular == "" || strings.HasSuffix(singular, "s") || strings.HasSuffix(singular, "se") {
		return cmp.Or(given, singular)
	}
	return singular + "s"
}

func isDead(p *store.PlayerEntity) bool {
	for _, b := range p.RawBlocks() {
		if block, ok := b.(blocks.PlayerBlock); ok {
			return block.Flags.Dead
		}
	}
	return false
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
	p, year := r.report(p)
	planet := game.Planet{
		Point: game.Point{X: p.X, Y: p.Y}, ID: p.PlanetNumber, Name: p.Name,
		Homeworld: p.IsHomeworld, Starbase: p.HasStarbase, Reported: year,
	}
	block := planetBlock(p)
	if p.Owner >= 0 {
		owner := p.Owner
		planet.Owner = &owner
	}
	if p.CanSeeEnvironment() {
		value := p.HabitabilityValue(r.store, r.player)
		planet.Value = &value
		planet.MaxPopulation = p.MaxPopulation(r.store, r.player)
		planet.Terraformed = &game.Terraformed{
			Value: p.TerraformedHabitabilityValue(r.store, r.player), Environment: environment(p.TerraformedEnvironment(r.player)),
			Alone: r.terraformedAlone(p),
		}
		present := environment(p.Environment())
		planet.Environment = &present
		original := present
		if p.IsTerraformed {
			original = game.Environment{Gravity: p.OrigGravity, Temperature: p.OrigTemperature, Radiation: p.OrigRadiation}
		}
		planet.Original = &original
		planet.Concentration = &game.Minerals{Ironium: p.IroniumConc, Boranium: p.BoraniumConc, Germanium: p.GermaniumConc}
	}
	planet.Surface = surface(p)
	switch {
	case r.mine(p.Owner):
		planet.Population = int(p.Population)
		planet.Installations = &game.Installations{Mines: p.Mines, Factories: p.Factories, Defenses: p.Defenses}
		planet.Economy = r.economy(p)
	case block != nil && p.Owner >= 0:
		planet.Population = block.PopEstimate
		planet.DefensesSeen = defensesSeen(block.DefensesEstimate)
	}
	if p.HasStarbase {
		if d, ok := r.store.StarbaseDesign(p.Owner, p.StarbaseDesign); ok {
			id := p.StarbaseDesign
			planet.StarbaseDesign, planet.StarbaseID = d.Name, &id
		}
	}
	return planet
}

// terraformedAlone is the value of the planet after the terraforming of each factor without the others.
func (r reader) terraformedAlone(p *store.PlanetEntity) game.Environment {
	best := p.TerraformedEnvironment(r.player)
	value := func(change func(*store.PlanetEntity)) int {
		changed := *p
		change(&changed)
		return changed.HabitabilityValue(r.store, r.player)
	}
	return game.Environment{
		Gravity:     value(func(p *store.PlanetEntity) { p.Gravity = best.Gravity }),
		Temperature: value(func(p *store.PlanetEntity) { p.Temperature = best.Temperature }),
		Radiation:   value(func(p *store.PlanetEntity) { p.Radiation = best.Radiation }),
	}
}

// layers are the parts that the original shows for each type of minefield (mpiTypeiItem in globalsui.c).
var layers = map[int]string{
	blocks.MinefieldTypeStandard: "Mine Dispenser 40", blocks.MinefieldTypeHeavy: "Heavy Dispenser 50", blocks.MinefieldTypeSpeedBump: "Speed Trap 20",
}

var minefieldTypes = map[int]string{
	blocks.MinefieldTypeStandard: "Standard", blocks.MinefieldTypeHeavy: "Heavy", blocks.MinefieldTypeSpeedBump: "Speed Bump",
}

// defensesSeen is the middle of each part of the estimate (PtDisplayPlanetPopInfo in popup.c of the original).
func defensesSeen(estimate int) *int {
	coverage := 0
	if estimate > 0 {
		coverage = estimate*6 + 3
	}
	return &coverage
}

// surface returns nil for what the player does not see. The file leaves out the minerals when there are none.
func surface(p *store.PlanetEntity) *game.Minerals {
	block := planetBlock(p)
	if block == nil || block.DetectionLevel < blocks.DetFull {
		return nil
	}
	return &game.Minerals{Ironium: int(p.Ironium), Boranium: int(p.Boranium), Germanium: int(p.Germanium)}
}

// cargo returns nil for what the player does not see.
func cargo(f *store.FleetEntity) *game.Cargo {
	if f.Meta().Quality < store.QualityPickPocket {
		return nil
	}
	c := f.GetCargo()
	return &game.Cargo{
		Minerals:  game.Minerals{Ironium: int(c.Ironium), Boranium: int(c.Boranium), Germanium: int(c.Germanium)},
		Colonists: int(c.Population), Fuel: int(c.Fuel),
	}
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
			Name: f.Name(), Ships: f.TotalShips(), Composition: r.composition(f), Primary: r.primary(f), Route: []game.Waypoint{},
			Cargo: cargo(f),
		}
		if r.mine(f.Owner) {
			fleet.Named = f.HasCustomName
			fleet.Route = r.route(f)
			fleet.Orders = r.orders(f)
		} else {
			fleet.Seen = &game.SeenFleet{Mass: int(f.Mass), Warp: f.Warp}
			if f.Warp > 0 { // the direction has no meaning otherwise
				fleet.Seen.Course = course(f.DeltaX, f.DeltaY)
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
			// As in the original, the traits of the other players are not known
			expert := r.mine(o.Owner) && r.player.PRT == blocks.PRTSpaceDemolition
			field := game.Minefield{
				Point: place, Owner: o.Owner, Number: o.Number, Radius: int(math.Sqrt(float64(o.MineCount))),
				Type: minefieldTypes[o.MinefieldType], Technology: layers[o.MinefieldType],
				Mines: int(o.MineCount), Detonating: o.Detonating, CanDetonate: expert && o.MinefieldType == blocks.MinefieldTypeStandard,
			}
			field.Decay = rules.Decay(&field, turn.Planets, expert, o.MinefieldType == blocks.MinefieldTypeSpeedBump)
			turn.Minefields = append(turn.Minefields, field)
		case o.IsPacket():
			turn.Packets = append(turn.Packets, game.Packet{
				Point: place, Owner: o.Owner, Number: o.Number, Warp: o.PacketWarp, Destination: o.DestinationPlanetID, Minerals: minerals(o), Capacity: capacity(o),
			})
		case o.IsSalvage:
			turn.Salvages = append(turn.Salvages, game.Salvage{
				Point: place, Owner: o.Owner, Number: o.Number, Minerals: minerals(o), Capacity: capacity(o),
			})
		case o.IsWormhole():
			turn.Wormholes = append(turn.Wormholes, game.Wormhole{Point: place, Owner: o.Owner, Number: o.Number, Destination: r.destination(o, all)})
		case o.IsTrader():
			// The game shows a course, but not where the trader stops
			turn.Traders = append(turn.Traders, game.Trader{
				Point: place, Owner: o.Owner, Number: o.Number, Warp: o.Warp, Course: course(o.XDest-o.X, o.YDest-o.Y),
				Met: o.MetBits>>turn.Player&1 == 1,
			})
		}
	}
}

func minerals(o *store.ObjectEntity) game.Minerals {
	return game.Minerals{Ironium: o.Ironium, Boranium: o.Boranium, Germanium: o.Germanium}
}

// capacity is in tens of kT in the files (ChgCargo in ship.c).
func capacity(o *store.ObjectEntity) int {
	return 10 * o.PacketMaxWeight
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
		for _, o := range r.store.Packets() {
			if r.mine(o.Owner) {
				add(o.X, o.Y, o.PacketWarp*o.PacketWarp, o.PacketWarp*o.PacketWarp)
			}
		}
	}
	list := []game.Scanner{}
	for _, s := range best {
		list = append(list, s)
	}
	slices.SortFunc(list, func(a, b game.Scanner) int { return cmp.Or(cmp.Compare(a.X, b.X), cmp.Compare(a.Y, b.Y)) })
	return list
}
