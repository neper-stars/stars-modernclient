package legacy

import (
	"github.com/neper-stars/houston/blocks"
	"github.com/neper-stars/houston/data"

	"github.com/neper-stars/stars-modernclient/engine/game"
)

// partKinds are the technologies that fit in a slot.
var partKinds = map[uint16]game.PartKind{
	data.SlotEngine:     game.EnginePart,
	data.SlotScanner:    game.ScannerPart,
	data.SlotShield:     game.ShieldPart,
	data.SlotArmor:      game.ArmorPart,
	data.SlotBeamWeapon: game.BeamPart,
	data.SlotTorpedo:    game.TorpedoPart,
	data.SlotBomb:       game.BombPart,
	data.SlotMining:     game.MiningPart,
	data.SlotMineLayer:  game.MineLayerPart,
	data.SlotOrbital:    game.OrbitalPart,
	data.SlotElectrical: game.ElectricalPart,
	data.SlotMechanical: game.MechanicalPart,
}

// partOf is what a part brings to a design. It is nil for the other kinds of technologies.
func partOf(kind uint16, id int) *game.Part {
	name, fits := partKinds[kind]
	if !fits {
		return nil
	}
	part := &game.Part{Kind: name}
	switch kind {
	case data.SlotEngine:
		part.Engine = partEngine(data.GetEngine(id))
		if id == data.EngineEnigmaPulsar {
			part.Thrust, part.Cloak = 1, 20
		}
	case data.SlotScanner:
		scanner := data.GetScanner(id)
		part.Scanner = &game.PartRanges{Normal: scanner.NormalRange, Penetrating: scanner.PenetratingRange}
		part.Cloak = scanner.CloakPercent
	case data.SlotShield:
		shield := data.GetShield(id)
		part.Shields, part.Armor, part.Cloak = shield.ShieldValue, shield.ArmorValue, shield.CloakPercent
		if id == data.ShieldLangstonShell {
			part.Cloak, part.Jamming, part.Scanner = 20, 5, &game.PartRanges{Normal: 50, Penetrating: 25}
		}
	case data.SlotArmor:
		armor := data.GetArmor(id)
		part.Armor, part.Shields, part.Cloak = armor.ArmorValue, armor.ShieldValue, armor.CloakPercent
		if id == data.ArmorMegaPolyShell {
			part.Cloak, part.Jamming, part.Scanner = 40, 20, &game.PartRanges{Normal: 80, Penetrating: 40}
		}
	case data.SlotBeamWeapon:
		beam := data.GetBeamWeapon(id)
		part.Weapon = &game.PartWeapon{Power: beam.Power, Range: beam.Range, Sapper: beam.IsSapper}
		if reach := beam.Range; !beam.IsSapper {
			if beam.IsGatling {
				reach = 4
			}
			part.Weapon.SweepRange = &reach
		}
		if id == data.BeamMultiContainedMunition {
			part.Cloak, part.Mines, part.Scanner = 20, 40, &game.PartRanges{Normal: 150, Penetrating: 75}
		}
	case data.SlotTorpedo:
		torpedo := data.GetTorpedo(id)
		part.Weapon = &game.PartWeapon{Power: torpedo.Power, Range: torpedo.Range}
	case data.SlotBomb:
		bomb := data.GetBomb(id)
		part.Weapon = &game.PartWeapon{Power: bomb.KillRate + bomb.StructureKill}
	case data.SlotMining:
		part.Robots = data.GetMiningRobot(id).MiningRate
		switch id {
		case data.MiningAlien:
			part.Cloak, part.Jamming, part.Thrust = 60, 30, 1
		case data.MiningOrbitalAdj:
			part.Cloak = 50
		}
	case data.SlotMineLayer:
		part.Mines = data.GetMineLayer(id).MinesPerYear
	case data.SlotElectrical:
		electrical(part, data.GetElectrical(id))
	case data.SlotMechanical:
		mechanical(part, data.GetMechanical(id))
	}
	return part
}

// slowBurn is the most that an engine can use at the speed of a battle, in percent.
const slowBurn = 120

func partEngine(engine *data.Engine) *game.PartEngine {
	fastest := len(engine.FuelPerMg) - 1
	if !safeEngines[engine.ID] {
		fastest--
		for fastest > 0 && engine.FuelPerMg[fastest] > slowBurn {
			fastest--
		}
	}
	return &game.PartEngine{Burns: engine.FuelPerMg[:], Steady: steadyEngines[engine.ID], Safe: safeEngines[engine.ID], BattleWarp: fastest}
}

func electrical(part *game.Part, from *data.Electrical) {
	part.Cloak, part.Initiative, part.FuelCapacity = from.CloakPercent, from.InitiativeBonus, from.FuelCapacity
	part.Jamming, part.Capacitor = from.BeamDeflection, from.CapacitorBonus
	switch from.ID {
	case data.ElecMultiFunctionPod:
		part.Jamming, part.Thrust = 10, 2
	case data.ElecTachyonDetector:
		part.Detectors = 1
	}
}

func mechanical(part *game.Part, from *data.Mechanical) {
	part.CargoCapacity, part.FuelCapacity, part.Armor = from.CargoCapacity, from.FuelCapacity, from.ArmorValue
	part.Colonizes, part.Jumps = from.Colonizer || from.OrbitalBuild, from.ID == data.MechJumpGate
	switch from.ID {
	case data.MechMultiCargoPod:
		part.Cloak = 20
	case data.MechManeuveringJet:
		part.Thrust = 2
	case data.MechOverthruster:
		part.Thrust = 4
	}
}

// What the ship designer says about the parts that only fit on some hulls.
const (
	onlyMiniColonizer = "The Settler's Delight engine may only be mounted on designs based on the Mini-Colonizer hull."
	onlyColonizer     = "The Orbital Construction Module may only be mounted on designs based on the Colonizer hull."
	onlyUnarmed       = "The Transport Cloaking module may not be placed on a hull that could possibly be used for offensive purposes."
)

// orbitals are how many hundreds of colonists each hull of starbase can have, for the race that lives there.
var orbitals = map[int]int{
	data.HullOrbitalFort: 2500, data.HullSpaceDock: 5000, data.HullSpaceStation: 10000, data.HullUltraStation: 20000, data.HullDeathStar: 30000,
}

// hullOf is what a design starts from. A stranger is somebody whose race the player does not know.
func (r reader) hullOf(hull *data.Hull, stranger bool) *game.Hull {
	layout := hull.Layout()
	h := &game.Hull{
		Starbase: hull.IsStarbase, Slots: []game.Slot{}, Refuses: map[string]string{},
		FuelCapacity: hull.FuelCapacity, Armor: hull.Armor, Initiative: hull.Initiative, Tanker: tankers[hull.ID], MineFactor: 1,
	}
	if class, known := classes[hull.ID]; known {
		h.Class = &class
	}
	for i, slot := range hull.Slots {
		s := game.Slot{X: layout.Slots[i].X, Y: layout.Slots[i].Y, Kinds: []game.PartKind{}, Count: slot.MaxItems, Required: slot.Category == data.SlotEngine}
		for _, kind := range technologyKinds {
			if name, fits := partKinds[kind.kind]; fits && slot.Accepts(kind.kind) {
				s.Kinds = append(s.Kinds, name)
			}
		}
		h.Slots = append(h.Slots, s)
	}
	if hold := layout.Hold; hold.Width > 0 {
		h.Hold = &game.Area{X: hold.X, Y: hold.Y, Width: hold.Width, Height: hold.Height}
	}
	if hull.ID == data.HullMiniMineLayer || hull.ID == data.HullSuperMineLayer {
		h.MineFactor = 2
	}
	refuse := func(kind uint16, id int, why string) {
		for _, k := range technologyKinds {
			if k.kind == kind {
				h.Refuses[data.GetItemName(k.names, id)] = why
			}
		}
	}
	if hull.ID != data.HullMiniColonyShip {
		refuse(data.SlotEngine, data.EngineSettlersDelight, onlyMiniColonizer)
	}
	if hull.ID != data.HullColonyShip {
		refuse(data.SlotMechanical, data.MechOrbitalConstructionModule, onlyColonizer)
	}
	if hull.Armed() {
		refuse(data.SlotElectrical, data.ElecTransportCloaking, onlyUnarmed)
	}
	if hull.IsStarbase && hull.ID != data.HullOrbitalFort {
		h.JammingLoss = 25
	}
	if hull.IsStarbase {
		if dock := hull.CargoCapacity; dock != anyDock {
			h.Dock = &dock
		}
		refuse(data.SlotElectrical, data.ElecTachyonDetector, "")
		refuse(data.SlotElectrical, data.ElecAntiMatterGenerator, "")
	} else {
		h.CargoCapacity = hull.CargoCapacity
	}
	if stranger {
		return h
	}
	if hull.IsStarbase && r.player.HasLRT(blocks.LRTImprovedStarbases) {
		h.Cloak = 40
	}
	if r.player.PRT == blocks.PRTSuperStealth {
		h.Cloak += stealthUnits
	}
	if r.player.PRT == blocks.PRTAlternateReality {
		h.MaxPopulation = orbitals[hull.ID] * peoplePerKT
	}
	if prt := data.GetPRT(r.player.PRT); prt != nil && prt.HasFleetIntrinsicScannerForHull(hull.ID) {
		ranges := prt.FleetIntrinsicScannerRange(r.player.Tech.Electronics)
		h.Scanner = &game.DesignScanner{Normal: ranges.NormalRange, Penetrating: ranges.PenetratingRange}
	}
	return h
}

const (
	hullPictures     = 4
	designNameLength = 31
)

func (r reader) designRules() game.DesignRules {
	rules := game.DesignRules{
		Ships: shipDesigns, Starbases: starbaseDesigns, NameLength: designNameLength, Pictures: hullPictures, InLine: mostInLine, ScannerFactor: 1,
	}
	if r.player.HasLRT(blocks.LRTRegeneratingShields) {
		rules.ArmorLoss, rules.ShieldBonus = 50, 40
	}
	if r.player.HasLRT(blocks.LRTNoAdvancedScanners) {
		rules.ScannerFactor = 2
	}
	if r.player.HasLRT(blocks.LRTImprovedStarbases) || r.player.PRT == blocks.PRTAlternateReality {
		rules.StarbaseDiscount = 20
	}
	return rules
}
