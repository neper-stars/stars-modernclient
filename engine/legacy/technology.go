package legacy

import (
	"fmt"
	"strconv"
	"strings"

	"github.com/neper-stars/houston/blocks"
	"github.com/neper-stars/houston/data"

	"github.com/neper-stars/stars-modernclient/engine/game"
	"github.com/neper-stars/stars-modernclient/engine/rules"
)

// Kinds of technologies that no slot of a ship can hold. With those of data.Slot..., they are the bits that the
// original gives to all kinds, in the order in which it shows them.
const (
	starbaseHull uint16 = 0x0400
	terraforming uint16 = 0x2000
	shipHull     uint16 = 0x4000
	planetary    uint16 = 0x8000
)

// technologyKinds are in the order of the original.
var technologyKinds = []struct {
	kind  uint16
	name  string
	names data.ItemCategory
}{
	{data.SlotEngine, "Engines", data.CategoryEngine},
	{data.SlotScanner, "Scanners", data.CategoryScanner},
	{data.SlotShield, "Shields", data.CategoryShield},
	{data.SlotArmor, "Armor", data.CategoryArmor},
	{data.SlotBeamWeapon, "Beam Weapons", data.CategoryBeamWeapon},
	{data.SlotTorpedo, "Torpedoes", data.CategoryTorpedo},
	{data.SlotBomb, "Bombs", data.CategoryBomb},
	{data.SlotMining, "Mining Robots", data.CategoryMiningRobo},
	{data.SlotMineLayer, "Mine Layers", data.CategoryMineLayer},
	{data.SlotOrbital, "Orbital", data.CategoryOrbital},
	{starbaseHull, "Starbase Hulls", data.CategoryEmpty},
	{data.SlotElectrical, "Electrical", data.CategoryElectrical},
	{data.SlotMechanical, "Mechanical", data.CategoryMechanical},
	{terraforming, "Terraforming", data.CategoryEmpty},
	{shipHull, "Ship Hulls", data.CategoryEmpty},
	{planetary, "Planetary", data.CategoryEmpty},
}

// technology is one of the original, with what it costs to this race.
type technology struct {
	name   string
	need   data.TechRequirements
	mass   int
	cost   data.Cost
	usable bool
	about  description
	hull   *data.Hull // of a hull
}

// technologies are all those that the race can use one day, and those that other races can use, but the ones of the
// Mystery Trader are secret until the player has them.
func (r reader) technologies() []game.Technology {
	return r.list(false, false)
}

// catalog has all that a design can hold, with the secrets. A stranger is somebody whose race the player does not know.
func (r reader) catalog(stranger bool) []game.Technology {
	return r.list(true, stranger)
}

func (r reader) list(secrets, stranger bool) []game.Technology {
	list := []game.Technology{}
	for _, kind := range technologyKinds {
		for item := 0; ; item++ {
			t, exists := r.technology(kind.kind, kind.names, item)
			if !exists {
				break
			}
			if !secrets && !t.usable && t.about.requirement == unknownOrigin(kind.kind) {
				continue
			}
			shown := r.shown(kind.kind, kind.name, item, t)
			if t.hull != nil {
				shown.Hull = r.hullOf(t.hull, stranger)
				shown.Hull.Cost = gameCost(t.cost)
			} else if shown.Part = partOf(kind.kind, item+1); shown.Part != nil {
				shown.Part.Cost = gameCost(t.cost)
			}
			list = append(list, shown)
		}
	}
	return list
}

// technology is the one with this number in the original, from 0.
func (r reader) technology(kind uint16, names data.ItemCategory, item int) (t technology, exists bool) {
	race, have, id := r.player.Traits(), r.player.Tech, item+1
	switch kind {
	case shipHull, starbaseHull:
		if kind == starbaseHull {
			item += data.HullOrbitalFort
		}
		hull := data.GetHull(item)
		if hull == nil || hull.IsStarbase != (kind == starbaseHull) {
			return t, false
		}
		t = technology{name: hull.Name, need: hull.Tech(), mass: hull.Mass, usable: race.CanUseHull(item), about: describeHull(hull), hull: hull}
		t.cost, _ = race.TrueHullCost(item, have)
	case terraforming:
		terraformer := data.GetTerraformer(id)
		if terraformer == nil {
			return t, false
		}
		t = technology{
			name: strings.Replace(terraformer.Name, "+", "±", 1), // as the game writes it
			need: terraformer.Tech, cost: terraformer.Cost, usable: race.CanUseTerraformer(id), about: describeTerraformer(terraformer),
		}
		if r.player.PRT == blocks.PRTClaimAdjuster {
			t.cost.Resources /= 2
		}
	case planetary:
		t = technology{usable: race.CanUsePlanetary(id)}
		if scanner := data.GetPlanetaryScanner(id); scanner != nil {
			t.name, t.need, t.cost, t.about = scanner.Name, scanner.Tech, scanner.Cost, describePlanetaryScanner(scanner)
			return t, true
		}
		defense := data.GetPlanetaryDefense(id)
		if defense == nil {
			return t, false
		}
		t.name, t.need, t.cost, t.about = defense.Name, defense.Tech, defense.Cost, describeDefense(defense)
		if defense.IsGenesisDevice {
			t.cost = race.TrueGenesisDeviceCost(have)
		}
	default:
		need, known := data.PartTech(kind, id)
		if !known {
			return t, false
		}
		t = technology{name: data.GetItemName(names, id), need: need, usable: race.CanUsePart(kind, id)}
		t.cost, _ = race.TruePartCost(kind, id, have)
		t.mass, t.about = describePart(kind, id)
	}
	return t, true
}

func (r reader) shown(kind uint16, category string, item int, t technology) game.Technology {
	if kind == starbaseHull || kind == data.SlotOrbital {
		t.cost = each(t.cost, t.cost, func(c, _ int) int { return c - c/2 })
	}
	result := game.Technology{
		Name: t.name, Category: category, Levels: map[game.TechField]int{}, Mass: t.mass, Cost: gameCost(t.cost),
		Stats: t.about.stats, Texts: t.about.texts, Warning: t.about.warning, Requirement: t.about.requirement,
		Fuel: t.about.fuel, SafeWarp: t.about.safeWarp, Coverage: t.about.coverage,
	}
	// Who has the total ones does not need the others
	result.Useful = t.usable && (kind != terraforming || item < data.TerraformTotal30 || !r.player.HasLRT(blocks.LRTTotalTerraforming))
	bare := true
	for i, level := range levels(t.need) {
		if level > 0 {
			result.Levels[fields[i]] = level
			bare = false
		}
	}
	if t.usable {
		research := r.development(t.need)
		result.Research = &research
		fixed := kind == terraforming || kind == planetary && item < data.DefenseGenesisDevice-1
		result.BleedingEdge = research == 0 && !bare && !fixed && r.player.HasLRT(blocks.LRTBleedingEdgeTechnology) && r.justLearned(t.need)
	}
	return result
}

// justLearned is true when a level is just what is needed.
func (r reader) justLearned(need data.TechRequirements) bool {
	have := levels(r.player.Tech)
	for i, level := range levels(need) {
		if level > 0 && have[i] == level {
			return true
		}
	}
	return false
}

// development is what the levels that miss will cost, as CostOfDevelopingItem of the original.
func (r reader) development(need data.TechRequirements) (cost int) {
	have, all := levels(r.player.Tech), 0
	for _, level := range have {
		all += level
	}
	prices, spent := r.studies()
	for i, wanted := range levels(need) {
		missing := -spent[i]
		for level := have[i]; level < wanted; level++ {
			next, _ := rules.NextLevel(level, all, prices[i], r.slowTech())
			missing += next
			all++
		}
		cost += max(0, missing)
	}
	return cost
}

// description is what the original writes about a technology.
type description struct {
	stats       []game.Stat
	texts       []string
	warning     string
	requirement string
	fuel        []int
	safeWarp    int
	coverage    []game.Coverage
}

func (d *description) stat(name, value string) {
	d.stats = append(d.stats, game.Stat{Name: name, Value: value})
}

func (d *description) text(format string, values ...any) {
	d.texts = append(d.texts, fmt.Sprintf(format, values...))
}

const (
	unlimited = "Unlimited"
	// infiniteDock is the capacity of a dock without a limit.
	infiniteDock = 0xFFFF
	// noLimit is for stargates.
	noLimit = -1

	originOfPart = "The origin of this part is unknown."
	originOfHull = "The origin of this hull is unknown."
	originOfWarp = "The origin of this engine is unknown. Adds 1/4 square of movement and provides 10% cloaking."
	originOfDoom = "The origin of this process is unknown."

	needsPacketPhysics = "This mass driver requires the primary racial trait of 'Packet Physics'."
	needsTraveler      = "This stargate requires the primary racial trait of 'Interstellar Traveler'."
	needsDemolition    = "This mine requires the primary racial trait of 'Space Demolition'."
	needsStealthCloak  = "This cloak requires the primary racial trait 'Super Stealth'."
	needsStealthShield = "This armor or shield requires the primary racial trait 'Super Stealth'."
	needsStealthHull   = "This hull requires the primary racial trait of 'Super Stealth'."
	needsStrengthHull  = "This hull requires the primary racial trait of 'Inner-Strength'."
	needsWarHull       = "This hull requires the primary racial trait of 'War Monger'."
	needsWarPart       = "This part requires the primary racial trait of 'War Monger'."
	needsExpansionHull = "This hull requires the primary racial trait of 'Hyper-Expansion'."
	needsDemolitionShp = "This hull requires the primary race trait of 'Space Demolition'."
	needsRemoteHull    = "This mining hull requires the lesser racial trait 'Advanced Remote Mining'."
	needsRemoteRobot   = "This robot miner requires the lesser racial trait 'Advanced Remote Mining'."
	needsStarbases     = "This starbase hull requires the lesser racial trait, 'Improved Starbases'."
	needsAdjusterPart  = "This part requires the primary racial trait of 'Claim Adjuster'."
	needsJammers       = "This jamming device requires the primary racial trait of 'Inner Strength'."
	notWithoutScanners = "This scanner will be unavailable if you have the lesser racial trait 'No Advanced Scanners'."
	notWithoutScoops   = "This engine will be unavailable if you have the lesser racial trait 'No Ramscoop Engines'."
	notExpansion       = "Stargates are not available if the primary race trait is 'Hyper-Expansion'."
	notReality         = "Planetary scanners and defenses are not available to 'Alternate Reality' races."
	builtInScanner     = "This hull will have a built-in scanner if the 'Jack of All Trades' primary racial trait is selected."

	detects = "Enemy fleets not orbiting a planet can be detected up to %d light years away."
	sees    = "This scanner can determine a planet's basic stats from a distance of up to %d light years. The scanner will also spot enemy fleets attempting to hide behind planets within range."
	cloaks  = "Cloaks any ship, reducing the range at which scanners detect it by up to %d%%."
)

// unknownOrigin is what the original writes about the gifts of the Mystery Trader.
func unknownOrigin(kind uint16) string {
	switch kind {
	case data.SlotEngine:
		return originOfWarp
	case shipHull:
		return originOfHull
	case planetary:
		return originOfDoom
	}
	return originOfPart
}

var partRequirements = map[uint16]map[int]string{
	data.SlotEngine: {
		data.EngineSettlersDelight:         "This engine can only be mounted on the Mini-Colonizer Hull and requires the primary racial trait 'Hyper-Expansion'.",
		data.EngineFuelMizer:               "This engine requires the lesser racial trait 'Improved fuel efficiency'.",
		data.EngineInterspace10:            "This engine requires the lesser racial trait 'No Ram Scoop Engines'.",
		data.EngineEnigmaPulsar:            originOfWarp,
		data.EngineRadiatingHydroRamScoop:  "This engine creates powerful waves of radiation and will kill some of your colonists if the midpoint of your race's Radiation band isn't at least 85mR.",
		data.EngineSubGalacticFuelScoop:    notWithoutScoops,
		data.EngineTransGalacticFuelScoop:  notWithoutScoops,
		data.EngineTransGalacticSuperScoop: notWithoutScoops,
		data.EngineTransGalacticMizerScoop: notWithoutScoops,
		data.EngineGalaxyScoop:             "This engine requires the lesser racial trait 'Improved fuel efficiency' and not 'No Ram Scoop Engines'.",
	},
	data.SlotScanner: {
		data.ScannerPickPocket:  "This scanner requires the primary racial trait 'Super Stealth'.",
		data.ScannerChameleon:   "This scanner requires the primary racial trait 'Super Stealth'.",
		data.ScannerRobberBaron: "This scanner requires the primary racial trait 'Super Stealth'.",
		data.ScannerFerret:      notWithoutScanners,
		data.ScannerDolphin:     notWithoutScanners,
		data.ScannerElephant:    notWithoutScanners,
	},
	data.SlotShield: {
		data.ShieldCrobySharmor:  "This shield requires the primary racial trait 'Inner-Strength'.",
		data.ShieldShadow:        needsStealthShield,
		data.ShieldLangstonShell: originOfPart,
	},
	data.SlotArmor: {
		data.ArmorFieldedKelarium:    "This armor requires the primary racial trait 'Inner-Strength'.",
		data.ArmorDepletedNeutronium: needsStealthShield,
		data.ArmorMegaPolyShell:      originOfPart,
	},
	data.SlotBeamWeapon: {
		data.BeamMiniGun:                "This part requires the primary racial trait of 'Inner-Strength'.",
		data.BeamGatlingNeutrinoCannon:  needsWarPart,
		data.BeamBlunderbuss:            needsWarPart,
		data.BeamMultiContainedMunition: originOfPart,
	},
	data.SlotTorpedo: {data.TorpedoAntiMatter: originOfPart},
	data.SlotBomb: {
		hushABoom: originOfPart,
		retroBomb: needsAdjusterPart,
		11:        smartBombNotStrength,
		12:        smartBombNotStrength,
		13:        smartBombNotStrength,
		14:        smartBombNotStrength,
		15:        smartBombNotStrength,
	},
	data.SlotMining: {
		data.MiningRoboMidget: needsRemoteRobot,
		data.MiningRobo:       notOnlyBasicRobot,
		data.MiningRoboMaxi:   notOnlyBasicRobot,
		data.MiningRoboSuper:  notOnlyBasicRobot,
		data.MiningRoboUltra:  needsRemoteRobot,
		data.MiningAlien:      originOfPart,
		data.MiningOrbitalAdj: needsAdjusterPart,
	},
	data.SlotMineLayer: {
		1:  needsDemolition,
		2:  "This part is unavailable to the 'War Monger'.",
		3:  needsDemolition,
		4:  needsDemolition,
		5:  needsDemolition,
		6:  needsDemolition,
		7:  needsDemolition,
		8:  "This mine requires the primary racial trait of 'Space Demolition' or 'Inner-Strength'.",
		9:  needsDemolition,
		10: needsDemolition,
	},
	data.SlotOrbital: {
		1:  notExpansion,
		2:  needsTraveler,
		3:  notExpansion,
		4:  notExpansion,
		5:  needsTraveler,
		6:  needsTraveler,
		7:  needsTraveler,
		8:  needsPacketPhysics,
		9:  needsPacketPhysics,
		11: needsPacketPhysics,
		12: needsPacketPhysics,
		14: needsPacketPhysics,
		15: needsPacketPhysics,
		16: needsPacketPhysics,
	},
	data.SlotElectrical: {
		data.ElecTransportCloaking:   needsStealthCloak,
		data.ElecUltraStealthCloak:   needsStealthCloak,
		data.ElecMultiFunctionPod:    originOfPart,
		data.ElecJammer10:            needsJammers,
		data.ElecJammer50:            needsJammers,
		data.ElecFluxCapacitor:       "This device requires the primary racial trait of 'Hyper Expansion'.",
		data.ElecEnergyDampener:      "This device requires the primary racial trait of 'Space Demolition'.",
		data.ElecTachyonDetector:     "This device requires the primary racial trait of 'Inner Strength'.",
		data.ElecAntiMatterGenerator: "This device requires the primary racial trait of 'Interstellar Traveler'.",
	},
	data.SlotMechanical: {
		data.MechColonizationModule:        "This part is not available to 'Alternate Reality' races.",
		data.MechOrbitalConstructionModule: "This part requires the primary racial trait of 'Alternate Reality'.",
		data.MechMultiCargoPod:             originOfPart,
		data.MechJumpGate:                  originOfPart,
	},
}

const (
	hushABoom            = 9
	retroBomb            = 10
	lastPlainBomb        = 5 // those that kill at least some colonists
	smartBombNotStrength = "This bomb will not be available if the primary race trait is 'Inner-Strength'."
	notOnlyBasicRobot    = "This robot miner will not be available if the lesser racial trait 'Only Basic Remote Mining' is selected."
)

// describePart is for what the slots of a ship or of a starbase hold.
func describePart(kind uint16, id int) (mass int, d description) {
	d.requirement = partRequirements[kind][id]
	switch kind {
	case data.SlotEngine:
		engine := data.GetEngine(id)
		fastest := len(engine.FuelPerMg) - 1
		d.fuel, d.safeWarp = engine.FuelPerMg[:], fastest-1
		if engine.SafeSpeed >= fastest {
			d.safeWarp = fastest
		}
		return engine.Mass, d
	case data.SlotScanner:
		return data.GetScanner(id).Mass, describeScanner(data.GetScanner(id), d)
	case data.SlotShield:
		shield := data.GetShield(id)
		d.stat("Shield Strength", strconv.Itoa(shield.ShieldValue))
		switch id {
		case data.ShieldShadow:
			d.text("This shield decreases the range at which enemy ships can see the ship by 35%%.")
		case data.ShieldCrobySharmor:
			d.text("This shield also contains an armor component which will absorb 65 damage points.")
		case data.ShieldLangstonShell:
			d.text("This shield also provides 65dp of armor, 5%% jamming, 10%% cloaking, and a 50/25 scanner.")
		}
		return shield.Mass, d
	case data.SlotArmor:
		armor := data.GetArmor(id)
		d.stat("Armor Strength", strconv.Itoa(armor.ArmorValue))
		switch id {
		case data.ArmorDepletedNeutronium:
			d.text("This armor decreases the range at which enemy ships can see the ship by 25%%.")
		case data.ArmorFieldedKelarium:
			d.text("This armor also acts as part shield which will absorb 50 damage points.")
		case data.ArmorMegaPolyShell:
			d.text("This part also acts as a 100dp shield, 20%% cloak, 20%% torpedo jammer, AND a 80/40 l.y. scanner.")
		}
		return armor.Mass, d
	case data.SlotBeamWeapon:
		return data.GetBeamWeapon(id).Mass, describeBeam(data.GetBeamWeapon(id), d)
	case data.SlotTorpedo:
		torpedo := data.GetTorpedo(id)
		d.stat("Power", strconv.Itoa(torpedo.Power))
		d.stat("Range", strconv.Itoa(torpedo.Range))
		d.stat("Initiative", strconv.Itoa(torpedo.Initiative))
		d.stat("Accuracy", strconv.Itoa(torpedo.Accuracy)+"%")
		if torpedo.IsCapital {
			d.text("Capital ship missiles do twice the stated damage if the enemy ship has no remaining shields.")
		}
		return torpedo.Mass, d
	case data.SlotBomb:
		return data.GetBomb(id).Mass, describeBomb(data.GetBomb(id), d)
	case data.SlotMining:
		return data.GetMiningRobot(id).Mass, describeRobot(data.GetMiningRobot(id), d)
	case data.SlotMineLayer:
		return data.GetMineLayer(id).Mass, describeMineLayer(data.GetMineLayer(id), d)
	case data.SlotOrbital:
		return data.GetOrbital(id).Mass, describeOrbital(data.GetOrbital(id), d)
	case data.SlotElectrical:
		return data.GetElectrical(id).Mass, describeElectrical(data.GetElectrical(id), d)
	case data.SlotMechanical:
		return data.GetMechanical(id).Mass, describeMechanical(data.GetMechanical(id), d)
	}
	return 0, d
}

func describeScanner(scanner *data.Scanner, d description) description {
	if scanner.NormalRange == 0 {
		d.text("Enemy fleets cannot be detected by this scanner unless they are at the same location as the scanner.")
	} else {
		d.text(detects, scanner.NormalRange)
	}
	switch {
	case scanner.ID == data.ScannerPickPocket:
		d.text("This scanner is capable of penetrating the defenses of enemy fleets allowing you to steal their cargo.")
	case scanner.ID == data.ScannerRobberBaron:
		d.text("This scanner can determine a planet's stats from a distance of 120 l.y. This scanner is capable of penetrating the defenses of enemy fleets and planets allowing you to steal their cargo.")
	case scanner.ID == data.ScannerChameleon:
		d.text("This scanner can determine a planet's basic stats from a distance of 45 light years. It also decreases the range at which enemy ships can see the ship by 20%%.")
	case scanner.PenetratingRange == 0:
		d.text("This scanner is capable of determining a planet's environment and composition while in orbit of the planet.")
	default:
		d.text(sees, scanner.PenetratingRange)
	}
	return d
}

func describeBeam(beam *data.BeamWeapon, d description) description {
	d.stat("Power", strconv.Itoa(beam.Power))
	d.stat("Range", strconv.Itoa(beam.Range))
	d.stat("Initiative", strconv.Itoa(beam.Initiative))
	switch {
	case beam.IsSapper:
		d.text("This weapon will only damage shields. It has no effect on armor.")
	case beam.IsGatling:
		d.text("This weapon hits all targets in range each time it is fired.")
		d.text("This weapon also makes an excellent mine sweeper capable of sweeping %d mines per year.", beam.Power*16)
	case beam.ID == data.BeamMultiContainedMunition:
		d.text("This part also acts as a 10%% cloak, increases torpedo accuracy up to 10%%, AND a 150/75 l.y. scanner.")
		d.text("This weapon can also bomb planets (2%% colonists killed, 5 installations destroyed) and lay 40 standard mines/year.")
	}
	return d
}

func describeBomb(bomb *data.Bomb, d description) description {
	if bomb.ID == retroBomb {
		d.text("This bomb does not kill colonists or destroy installations. This bomb 'unterraforms' planets toward their original state up to 1%% per variable per bombing run. Planetary defenses have no effect on this bomb.")
		return d
	}
	d.text("This bomb will kill approximately %d.%d%% of a planet's population each year.", bomb.KillRate/10, bomb.KillRate%10)
	switch {
	case bomb.IsSmart:
		d.text("Smart bombs are not strictly additive and have no minimum kill value. Defenses are less effective against these bombs.")
	case bomb.ID <= lastPlainBomb:
		d.text("If a planet has no defenses this bomb is guaranteed to kill at least %d colonists.", 300)
	}
	if bomb.StructureKill == 0 {
		d.text("This bomb will not damage a planet's mines or factories.")
	} else {
		d.text("This bomb will destroy approximately %d of a planet's mines, factories, and/or defenses each year.", bomb.StructureKill)
	}
	return d
}

func describeRobot(robot *data.MiningRobot, d description) description {
	if robot.ID == data.MiningOrbitalAdj {
		d.text("This modified mining robot terraforms inhabited planets by 1%% per year. It has a positive effect on friendly planets, a negative effect on neutral and enemy planets. It also provides 25%% cloaking.")
		return d
	}
	d.text("This module contains robots capable of mining up to %dkT of each mineral (depending on concentration) from an uninhabited planet the ship is orbiting. The fleet must have orders set to 'Remote Mining'.", robot.MiningRate)
	if robot.ID == data.MiningAlien {
		d.text("This module also acts as a 30%% cloak, 30%% jammer, and half a maneuvering jet.")
	}
	return d
}

// minefields are what the fields of each type do, in the words of the original.
var minefields = map[string]struct{ speed, hit, ship, fleet string }{
	"Normal": {"Warp 4", "0.3%", "100 (125) / engine", "500 (600)"},
	"Heavy":  {"Warp 6", "1.0%", "500 (600) / engine", "2000 (2500)"},
	"Speed":  {"Warp 5", "3.5%", "0 (0) / engine", "0 (0)"},
}

func describeMineLayer(layer *data.MineLayer, d description) description {
	field := minefields[layer.MineType]
	d.stat("Mines laid per year", strconv.Itoa(layer.MinesPerYear))
	d.stat("Maximum safe speed", field.speed)
	d.stat("Chance / l.y. of a hit", field.hit)
	d.stat("Dmg done to each ship", field.ship)
	d.stat("Min damage done to fleet", field.fleet)
	d.text("Numbers in parenthesis are for fleets containing a ship with ram scoop engines. Note that the chance of hitting a mine goes up the %% listed for EACH warp you exceed the safe speed.")
	return d
}

func describeOrbital(orbital *data.Orbital, d description) description {
	if orbital.IsMassDriver {
		d.stat("Warp", strconv.Itoa(orbital.WarpSpeed))
		d.text("Allows planets to fling mineral packets at other planets.")
		d.warning = "Warning: The receiving planet must have a mass driver at least as capable or it will take damage."
		if orbital.WarpSpeed == 5 { // nothing is less capable
			d.warning = "Warning: The receiving planet must have a mass driver or it will take damage."
		}
		return d
	}
	d.text("Allows fleets without cargo to jump to any other planet with a Stargate in a single year.")
	mass, distance := unlimited, unlimited
	if orbital.MassLimit != noLimit {
		mass = fmt.Sprintf("%dkT", orbital.MassLimit)
	}
	if orbital.RangeLimit != noLimit {
		distance = fmt.Sprintf("%d light years", orbital.RangeLimit)
	}
	d.stat("Safe hull mass", mass)
	d.stat("Safe range", distance)
	const stretch = 5 // how far the limits can be exceeded
	switch {
	case orbital.MassLimit == noLimit && orbital.RangeLimit == noLimit:
	case orbital.MassLimit == noLimit:
		d.warning = fmt.Sprintf("Warning: Ships can be successfully gated up to %d l.y. but exceeding the stated limits may cause damage to the fleet.", stretch*orbital.RangeLimit)
	case orbital.RangeLimit == noLimit:
		d.warning = fmt.Sprintf("Warning: Ships up to %dkT can be successfully gated but exceeding the stated limits may cause damage to the fleet.", stretch*orbital.MassLimit)
	default:
		d.warning = fmt.Sprintf("Warning: Ships up to %dkT might be successfully gated up to %d l.y. but exceeding the stated limits will cause damage to the fleet.", stretch*orbital.MassLimit, stretch*orbital.RangeLimit)
	}
	return d
}

func describeElectrical(part *data.Electrical, d description) description {
	switch part.ID {
	case data.ElecTransportCloaking:
		d.text("Cloaks unarmed hulls, reducing the range at which scanners detect it by up to 75%%")
	case data.ElecStealthCloak:
		d.text(cloaks, 35)
	case data.ElecSuperStealthCloak:
		d.text(cloaks, 55)
	case data.ElecUltraStealthCloak:
		d.text(cloaks, 85)
	case data.ElecMultiFunctionPod:
		d.text("Cloaks any ship by up to 30%%, acts as a 10%% jammer and maneuvering jet.")
	case data.ElecEnergyDampener:
		d.text("Slows all ships in combat by 1 square of movement.")
	case data.ElecTachyonDetector:
		d.text("Reduces the effectiveness of other players cloaks by 5%%")
	case data.ElecAntiMatterGenerator:
		d.text("Acts as a 200mg anti-matter fuel tank and generates 50mg of fuel every year.")
	case data.ElecEnergyCapacitor, data.ElecFluxCapacitor:
		d.text("Increases the damage done by all beam weapons on the ship by %d%%.", part.CapacitorBonus)
	case data.ElecJammer10, data.ElecJammer20, data.ElecJammer30, data.ElecJammer50:
		d.text("Has a %d%% chance of deflecting incoming torpedoes. Deflected torpedoes will still reduce shields (if any by 1/8 the damage value).", part.BeamDeflection)
	case data.ElecBattleComputer, data.ElecBattleSuperComputer, data.ElecBattleNexus:
		d.text("The module increases the accuracy of your torpedoes by %d%% and increases your initiative by %d. If an enemy ship has jammers the computer acts to offset their effects.", part.TorpedoAccuracy, part.InitiativeBonus)
	}
	return d
}

func describeMechanical(part *data.Mechanical, d description) description {
	switch part.ID {
	case data.MechManeuveringJet:
		d.text("Increases speed in battle by 1/%d square of movement.", 4)
	case data.MechOverthruster:
		d.text("Increases speed in battle by 1/%d square of movement.", 2)
	case data.MechFuelTank, data.MechSuperFuelTank:
		d.text("This pod increases the fuel capacity of the ship by %dmg.", part.FuelCapacity)
	case data.MechCargoPod, data.MechSuperCargoPod:
		d.text("This pod increases the cargo capacity of the ship by %dkT.", part.CargoCapacity)
	case data.MechMultiCargoPod:
		d.text("This pod increases the cargo capacity of the ship by 250kT, provides a 10%% cloak and 50dp of armor.")
	case data.MechJumpGate:
		d.text("This device allows a ship to jump to planetary stargates. The range and weight limits are determined by the destination stargate.")
	case data.MechColonizationModule:
		d.text("This pod allows a ship to colonize a planet and will dismantle the ship upon arrival and convert it into supplies for the colonists.")
	case data.MechOrbitalConstructionModule:
		d.text("This module contains an empty orbital hull which can be deployed in orbit of an uninhabited planet. The pod also contains viral weapons capable of killing 2000 enemy colonists per attack.")
	case data.MechBeamDeflector:
		d.text("The deflector decreases the damage done by beam weapons to the ship by up to 10%%.")
	}
	return d
}

var hullRequirements = map[int]string{
	data.HullMiniColonyShip: needsExpansionHull,
	data.HullMetaMorph:      needsExpansionHull,
	data.HullSuperFreighter: needsStrengthHull,
	data.HullFuelTransport:  needsStrengthHull,
	data.HullMaxiMiner:      "This hull is unavailable if you have the race disadvantage of 'Only basic remote mining'.",
	data.HullMidgetMiner:    needsRemoteHull,
	data.HullMiner:          needsRemoteHull,
	data.HullUltraMiner:     needsRemoteHull,
	data.HullDreadnought:    needsWarHull,
	data.HullBattleCruiser:  needsWarHull,
	data.HullRogue:          needsStealthHull,
	data.HullStealthBomber:  needsStealthHull,
	data.HullMiniMineLayer:  needsDemolitionShp,
	data.HullSuperMineLayer: needsDemolitionShp,
	data.HullScout:          builtInScanner,
	data.HullFrigate:        builtInScanner,
	data.HullDestroyer:      builtInScanner,
	data.HullMiniMorph:      originOfHull,
	data.HullSpaceDock:      needsStarbases,
	data.HullUltraStation:   needsStarbases,
	data.HullDeathStar:      "This hull requires the primary racial trait of 'Alternate Reality'.",
}

func describeHull(hull *data.Hull) (d description) {
	d.requirement = hullRequirements[hull.ID]
	switch {
	case !hull.IsStarbase:
		d.stat("Fuel Capacity", fmt.Sprintf("%dmg", hull.FuelCapacity))
		d.stat("Cargo Capacity", fmt.Sprintf("%dkT", hull.CargoCapacity))
	case hull.CargoCapacity == 0:
		d.text("This starbase hull does not have a space dock and can not build ships.")
	default:
		d.text("This starbase hull has a space dock and can build ships.")
		dock := unlimited
		if hull.CargoCapacity != infiniteDock {
			dock = fmt.Sprintf("%dkT", hull.CargoCapacity)
		}
		d.stat("Dock Capacity", dock)
	}
	d.stat("Armor Strength", strconv.Itoa(hull.Armor))
	d.stat("Initiative", strconv.Itoa(hull.Initiative))
	const refuels = "This hull will manufacture 200 units of fuel each year. Ships in the same fleet will heal %d%% faster."
	switch hull.ID {
	case data.HullFuelTransport:
		d.text(refuels, 5)
	case data.HullSuperFuelXport:
		d.text(refuels, 10)
	case data.HullMiniMineLayer, data.HullSuperMineLayer:
		d.text("This hull will double the efficiency of the all mine laying pods placed in it.")
	}
	return d
}

func describeTerraformer(terraformer *data.Terraformer) (d description) {
	if terraformer.ID <= data.TerraformTotal30 {
		d.requirement = "Total terraforming requires the lesser racial trait, 'Total terraforming.'"
		d.text("Allows you to modify any of a planet's three environment variables up to %d%% from its original value.", terraformer.TerraformRate)
		return d
	}
	variable := terraformer.TerraformType
	if variable == "Temp" {
		variable = "Temperature"
	}
	d.text("Allows you to modify a planet's %s by up to %d%% from its original value.", variable, terraformer.TerraformRate)
	return d
}

func describePlanetaryScanner(scanner *data.PlanetaryScanner) (d description) {
	d.requirement = notReality
	d.text(detects, scanner.NormalRange)
	if scanner.PenetratingRange > 0 {
		d.requirement = notWithoutScanners
		d.text(sees, scanner.PenetratingRange)
	}
	return d
}

func describeDefense(defense *data.PlanetaryDefense) (d description) {
	if defense.IsGenesisDevice {
		d.requirement = originOfDoom
		d.text("This process gives a planet a new birth. All traces of civilization (aside from the people) are eliminated as the planet revitalizes itself into an entirely new world.")
		return d
	}
	d.requirement = notReality
	if defense.ID > data.DefenseMissileBattery {
		d.requirement = "This planetary defense is unavailable with the primary racial trait of 'War Monger' or 'Alternate Reality'."
	}
	smart := *defense
	smart.DefenseValue /= 2
	for quantity := 20; quantity <= 100; quantity += 20 {
		d.coverage = append(d.coverage, game.Coverage{Defenses: quantity, Standard: coverage(defense, quantity), Smart: coverage(&smart, quantity)})
	}
	return d
}

func (r reader) gotoTechnology(kind uint16, item int) *game.Goto {
	for _, k := range technologyKinds {
		if k.kind == kind {
			if t, exists := r.technology(kind, k.names, item); exists {
				return &game.Goto{Kind: game.GotoTechnology, Name: t.name}
			}
		}
	}
	return nil
}
