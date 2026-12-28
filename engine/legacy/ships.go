package legacy

import (
	"cmp"
	"slices"

	"github.com/neper-stars/houston/blocks"
	"github.com/neper-stars/houston/data"
	"github.com/neper-stars/houston/store"

	"github.com/neper-stars/stars-modernclient/engine/game"
	"github.com/neper-stars/stars-modernclient/engine/rules"
)

// classes is imdCategory in the table of hulls of the original (data/parts/hulls.yaml of stars).
var classes = map[int]game.ShipClass{
	data.HullSmallFreighter:  game.Freighter,
	data.HullMediumFreighter: game.Freighter,
	data.HullLargeFreighter:  game.Freighter,
	data.HullSuperFreighter:  game.Freighter,
	data.HullScout:           game.Scout,
	data.HullFrigate:         game.Scout,
	data.HullDestroyer:       game.Scout,
	data.HullCruiser:         game.Warship,
	data.HullBattleCruiser:   game.Warship,
	data.HullBattleship:      game.Warship,
	data.HullDreadnought:     game.Warship,
	data.HullPrivateer:       game.Utility,
	data.HullRogue:           game.Utility,
	data.HullGalleon:         game.Utility,
	data.HullMiniColonyShip:  game.Colony,
	data.HullColonyShip:      game.Colony,
	data.HullMiniBomber:      game.Bomber,
	data.HullB17Bomber:       game.Bomber,
	data.HullStealthBomber:   game.Bomber,
	data.HullB52Bomber:       game.Bomber,
	data.HullMidgetMiner:     game.Miner,
	data.HullMiniMiner:       game.Miner,
	data.HullMiner:           game.Miner,
	data.HullMaxiMiner:       game.Miner,
	data.HullUltraMiner:      game.Miner,
	data.HullFuelTransport:   game.FuelTransport,
	data.HullSuperFuelXport:  game.FuelTransport,
	data.HullMiniMineLayer:   game.Utility,
	data.HullSuperMineLayer:  game.Utility,
	data.HullNubian:          game.Utility,
	data.HullMiniMorph:       game.Utility,
	data.HullMetaMorph:       game.Utility,
}

// stealthUnits hide each kT of the ships of a Super Stealth race.
const stealthUnits = 300

// drawings are the designs of the turn, and what it takes to make them.
type drawings struct {
	workshop         *rules.Workshop
	ships, starbases []game.Design
	others           []game.Design
}

func (r reader) drawings() drawings {
	owner := r.player.PlayerNumber
	d := drawings{workshop: rules.NewWorkshop(r.catalog(false), r.designRules()), others: []game.Design{}}
	d.ships = designs(d.workshop, r.store.ShipDesignsByOwner(owner))
	d.starbases = designs(d.workshop, r.store.StarbaseDesignsByOwner(owner))
	if r.player.PRT == blocks.PRTAlternateReality {
		// It lives in them
		for i := range d.starbases {
			d.starbases[i].Permanent = i == 0 || d.starbases[i].Existing > 0
		}
	}
	abroad := rules.NewWorkshop(r.catalog(true), game.DesignRules{ScannerFactor: 1})
	for _, p := range r.store.AllPlayers() {
		if p.PlayerNumber != owner {
			d.others = append(d.others, designs(abroad, r.store.ShipDesignsByOwner(p.PlayerNumber))...)
			d.others = append(d.others, designs(abroad, r.store.StarbaseDesignsByOwner(p.PlayerNumber))...)
		}
	}
	return d
}

func designs(w *rules.Workshop, from []*store.DesignEntity) []game.Design {
	list := []game.Design{}
	for _, d := range from {
		list = append(list, design(w, d))
	}
	slices.SortFunc(list, func(a, b game.Design) int { return cmp.Compare(a.ID, b.ID) })
	return list
}

func design(w *rules.Workshop, from *store.DesignEntity) game.Design {
	plan := game.Blueprint{Name: from.Name}
	block, full := blocks.DesignBlock{}, false
	for _, b := range from.RawBlocks() {
		if found, ok := b.(blocks.DesignBlock); ok {
			block, full = found, found.IsFullDesign
		}
	}
	hull := from.Hull()
	if hull != nil {
		plan.Hull, plan.Picture = hull.Name, block.Pic%hullPictures
		if full {
			plan.Slots = make([]game.Fitting, len(hull.Slots))
			for _, item := range from.EquippedItems() {
				if item.SlotIndex < len(plan.Slots) {
					plan.Slots[item.SlotIndex] = game.Fitting{Part: partName(item.Category, item.ItemID), Count: item.Count}
				}
			}
		}
	}
	d, err := w.Design(plan)
	if err != nil { // a hull or a part that this version does not know
		d = game.Design{Blueprint: plan}
	}
	d.ID, d.Owner, d.Received = from.DesignNumber, from.Owner, block.IsTransferred
	d.Existing, d.Built = int(block.TotalRemaining), int(block.TotalBuilt)
	if !full || err != nil {
		d.Mass = from.Mass()
	}
	return d
}

func partName(category uint16, id int) string {
	for _, kind := range technologyKinds {
		if kind.kind == category {
			return data.GetItemName(kind.names, id)
		}
	}
	return ""
}

func (r reader) composition(f *store.FleetEntity) []game.Squadron {
	list := []game.Squadron{}
	for number, ships := range f.ShipCounts {
		if ships == 0 {
			continue
		}
		squadron := game.Squadron{Design: number, Ships: ships}
		if f.DamagedShipTypes&(1<<number) != 0 {
			damage := blocks.DV(f.DamagedShipInfo[number])
			squadron.Damaged, squadron.Damage = damage.PctSh(), damage.PctDp()
		}
		if d, ok := r.store.Design(f.Owner, number); ok {
			squadron.Name = d.Name
			if class, known := classes[d.HullId]; known {
				squadron.Class = &class
			}
		}
		list = append(list, squadron)
	}
	return list
}

func (r reader) primary(f *store.FleetEntity) int {
	slot, _ := blocks.PrimaryDesignSlot(f.ShipCounts, func(slot int) int {
		if d, ok := r.store.Design(f.Owner, slot); ok {
			return d.HullId
		}
		return -1
	})
	return slot
}
