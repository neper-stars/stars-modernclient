package legacy

import (
	"math"

	"github.com/neper-stars/houston/blocks"
	"github.com/neper-stars/houston/store"

	"github.com/neper-stars/stars-modernclient/engine/game"
)

var taskKinds = map[int]game.TaskKind{
	blocks.WaypointTaskTransport:    game.TaskTransport,
	blocks.WaypointTaskColonize:     game.TaskColonize,
	blocks.WaypointTaskRemoteMining: game.TaskRemoteMine,
	blocks.WaypointTaskMergeFleet:   game.TaskMerge,
	blocks.WaypointTaskScrapFleet:   game.TaskScrap,
	blocks.WaypointTaskLayMines:     game.TaskLayMines,
	blocks.WaypointTaskPatrol:       game.TaskPatrol,
	blocks.WaypointTaskRoute:        game.TaskRoute,
	blocks.WaypointTaskTransfer:     game.TaskTransfer,
}

var transportActions = map[int]game.TransportAction{
	blocks.TransportTaskLoadAll:        game.LoadAll,
	blocks.TransportTaskUnloadAll:      game.UnloadAll,
	blocks.TransportTaskLoadExactly:    game.LoadExactly,
	blocks.TransportTaskUnloadExactly:  game.UnloadExactly,
	blocks.TransportTaskFillToPercent:  game.FillTo,
	blocks.TransportTaskWaitForPercent: game.WaitFor,
	blocks.TransportTaskLoadDunnage:    game.LoadDunnage,
	blocks.TransportTaskSetAmountTo:    game.SetAmountTo,
	blocks.TransportTaskSetWaypointTo:  game.SetWaypointTo,
}

var cargoNames = [blocks.TransportCargoTypeCount]string{
	blocks.CargoIronium:   "ironium",
	blocks.CargoBoranium:  "boranium",
	blocks.CargoGermanium: "germanium",
	blocks.CargoColonists: "colonists",
	blocks.CargoFuel:      "fuel",
}

// layMinesForever is the first time of mine laying that means until another order. 0 is one year.
const layMinesForever = 5

func (r reader) orders(f *store.FleetEntity) *game.Orders {
	o := &game.Orders{Mass: int(f.GetTotalMass(r.store)), Cloak: f.CloakPercent(r.store), Repeat: f.RepeatOrders}
	if plan, ok := r.store.BattlePlan(f.Owner, f.BattlePlan); ok {
		o.BattlePlan = plan.Name
	}
	if len(f.Waypoints) > 0 {
		o.Here = task(f.Waypoints[0])
	}
	for _, d := range f.GetDesigns(r.store) {
		normal, heavy, speed := d.Design.GetMinelayingRate()
		o.Mines += (normal + heavy + speed) * d.Count
		o.Sweeps += d.Design.GetMinesweepRate() * d.Count
		o.FuelCapacity += d.Design.GetFuelCapacity() * d.Count
		o.CargoCapacity += d.Design.GetCargoCapacity() * d.Count
	}
	if distance, infinite := r.rulesFleet(f).Range(); !infinite {
		o.Range = &distance
	}
	return o
}

func (r reader) route(f *store.FleetEntity) []game.Waypoint {
	list := []game.Waypoint{}
	fuel := r.rulesFleet(f).FuelUse(r.legs(f))
	for i, w := range f.Waypoints {
		if i == 0 { // where the fleet is
			continue
		}
		waypoint := game.Waypoint{Point: game.Point{X: w.X, Y: w.Y}, Name: r.target(w), Leg: r.leg(w), Fuel: fuel[i-1]}
		if !waypoint.Stargate {
			previous := f.Waypoints[i-1]
			waypoint.Years = flight(w.X-previous.X, w.Y-previous.Y, w.Warp)
		}
		list = append(list, waypoint)
	}
	return list
}

func (r reader) leg(w *store.WaypointEntity) game.Leg {
	leg := game.Leg{To: r.targetOf(w), Warp: w.Warp, Task: task(w)}
	if w.Warp == blocks.WarpStargate {
		leg.Warp, leg.Stargate = 0, true
	}
	return leg
}

// flight is CchGetETA of the original: the fraction of a light-year does not count.
func flight(dx, dy, warp int) *int {
	if warp == 0 {
		return nil
	}
	speed := warp * warp
	years := max(1, (int(math.Hypot(float64(dx), float64(dy)))+speed-1)/speed)
	return &years
}

// targetOf identifies what is at a waypoint.
func (r reader) targetOf(w *store.WaypointEntity) game.Target {
	t := game.Target{Kind: game.TargetSpace, Point: game.Point{X: w.X, Y: w.Y}}
	owner, number := w.PositionObject>>fleetNumberBits, w.PositionObject&(1<<fleetNumberBits-1)
	switch w.PositionObjectType {
	case blocks.WaypointTargetPlanet:
		t.Kind, t.Number = game.TargetPlanet, w.PositionObject
	case blocks.WaypointTargetFleet:
		t.Kind, t.Owner, t.Number = game.TargetFleet, owner, number
	case blocks.WaypointTargetWormhole:
		kind := owner >> ownerBits & 0x7
		owner &= 1<<ownerBits - 1
		t.Owner, t.Number = owner, number
		for name, k := range objectKinds {
			if k == kind && name != game.TargetSalvage {
				t.Kind = name
			}
		}
		if o, ok := r.store.Object(kind, owner, number); ok {
			t.Kind = objectKind(o)
		}
	}
	return t
}

func objectKind(o *store.ObjectEntity) game.TargetKind {
	switch {
	case o.IsMinefield():
		return game.TargetMinefield
	case o.IsPacket():
		return game.TargetPacket
	case o.IsSalvage:
		return game.TargetSalvage
	case o.IsWormhole():
		return game.TargetWormhole
	default:
		return game.TargetTrader
	}
}

// target is the name of what is at a waypoint.
func (r reader) target(w *store.WaypointEntity) string {
	switch w.PositionObjectType {
	case blocks.WaypointTargetPlanet:
		if p, ok := r.store.Planet(w.PositionObject); ok {
			return p.Name
		}
	case blocks.WaypointTargetFleet:
		// Its number has the owner in the bits above
		if f, ok := r.store.Fleet(w.PositionObject>>fleetNumberBits, w.PositionObject&(1<<fleetNumberBits-1)); ok {
			return f.Name()
		}
	case blocks.WaypointTargetWormhole: // or another object: its number has the kind above the owner
		number, owner, kind := w.PositionObject&(1<<fleetNumberBits-1), w.PositionObject>>fleetNumberBits&0xF, w.PositionObject>>(fleetNumberBits+ownerBits)&0x7
		if o, ok := r.store.Object(kind, owner, number); ok {
			return objectName(o)
		}
	}
	return ""
}

// The numbers of fleets and objects have the owner above these bits, and those of objects their kind above.
const (
	fleetNumberBits = 9
	ownerBits       = 4
)

// objectName gives the names of PszGetThingName in the original.
func objectName(o *store.ObjectEntity) string {
	switch {
	case o.IsPacket():
		return "Mineral Packet"
	case o.IsSalvage:
		return "Salvage"
	case o.IsWormhole():
		return "Wormhole"
	case o.IsTrader():
		return "Mystery Trader"
	}
	return ""
}

func task(w *store.WaypointEntity) *game.Task {
	kind, ok := taskKinds[w.Task]
	if !ok || !w.ValidTask {
		return nil
	}
	t := &game.Task{Kind: kind, Transports: []game.Transport{}}
	switch kind {
	case game.TaskTransport:
		for cargo, order := range w.TransportOrders {
			if action, ok := transportActions[order.Action]; ok {
				t.Transports = append(t.Transports, game.Transport{Cargo: cargoNames[cargo], Action: action, Amount: order.Value})
			}
		}
	case game.TaskLayMines:
		if w.LayMinesTime < layMinesForever {
			years := w.LayMinesTime + 1
			t.Years = &years
		}
	case game.TaskPatrol:
		if w.PatrolRange < blocks.PatrolRangeAnyEnemy {
			distance := blocks.PatrolRangeLY(w.PatrolRange)
			t.Range = &distance
		}
		if w.PatrolWarp > 0 {
			warp := w.PatrolWarp
			t.Warp = &warp
		}
	case game.TaskTransfer:
		player := w.TransferTo
		t.Player = &player
	default:
	}
	return t
}
