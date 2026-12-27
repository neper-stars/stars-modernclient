package legacy

import (
	"fmt"
	"maps"
	"slices"

	"github.com/neper-stars/houston/blocks"
	"github.com/neper-stars/houston/data"
	"github.com/neper-stars/houston/orders"

	"github.com/neper-stars/stars-modernclient/engine/game"
)

// lines are what the orders change of the queue of a planet.
type lines struct {
	present []blocks.QueueItem
	// started have work done, which a new queue keeps.
	started []blocks.QueueItem
	// base is nil without a starbase.
	base *game.Design
}

// forget what was done for some items.
func (q *lines) forget(item func(blocks.QueueItem) bool) {
	q.started = slices.DeleteFunc(q.started, item)
	for i := range q.present {
		if item(q.present[i]) {
			q.present[i].CompletePercent = 0
		}
	}
}

func (c *compiler) addDesigns() {
	c.drawn = c.drawings()
	for _, d := range c.drawn.ships {
		c.designs[game.DesignID{Number: d.ID}] = d
	}
	for _, d := range c.drawn.starbases {
		c.designs[game.DesignID{Starbase: true, Number: d.ID}] = d
	}
	for _, p := range c.store.PlanetsByOwner(c.player.PlayerNumber) {
		q := &lines{base: c.presentBase(p)}
		if queue, ok := c.store.ProductionQueue(p.PlanetNumber); ok {
			for _, item := range queue.Items {
				q.present = append(q.present, blocks.QueueItem(item))
				if item.CompletePercent > 0 {
					q.started = append(q.started, blocks.QueueItem(item))
				}
			}
		}
		c.queues[p.PlanetNumber] = q
	}
}

// builds is false for the ships that a planet cannot build. The host would build them.
func (c *compiler) builds(q *lines, id game.DesignID) bool {
	d := c.designs[id]
	return !d.Received && (id.Starbase || q.base != nil && c.drawn.workshop.Dock(q.base.Blueprint, d.Mass))
}

func (c *compiler) design(change *game.DesignChange) error {
	if c.designs[change.DesignID].Permanent {
		return fmt.Errorf("design %d cannot be changed", change.Number)
	}
	made, err := c.drawn.workshop.Design(change.Blueprint)
	if err != nil {
		return err
	}
	wanted, err := blueprint(change)
	if err != nil {
		return err
	}
	if _, exists := c.designs[change.DesignID]; exists {
		err = c.file.ChangeDesign(change.Number, wanted)
	} else {
		err = c.file.CreateDesign(change.Number, wanted)
	}
	if err != nil {
		return err
	}
	made.ID = change.Number
	c.designs[change.DesignID] = made
	item := itemOf(change.DesignID)
	for _, planet := range slices.Sorted(maps.Keys(c.queues)) {
		q := c.queues[planet]
		q.forget(item)
		if !c.builds(q, change.DesignID) {
			if err := c.dequeue(planet, item); err != nil {
				return err
			}
		}
	}
	return nil
}

func (c *compiler) deleteDesign(id game.DesignID) error {
	if c.designs[id].Permanent {
		return fmt.Errorf("design %d cannot be deleted", id.Number)
	}
	if err := c.file.DeleteDesign(id.Number, id.Starbase); err != nil {
		return err
	}
	delete(c.designs, id)
	item := itemOf(id)
	for _, planet := range slices.Sorted(maps.Keys(c.queues)) {
		q := c.queues[planet]
		q.forget(item)
		if id.Starbase && q.base != nil && q.base.ID == id.Number {
			q.base = nil
			q.present = slices.DeleteFunc(q.present, needsStarbase)
			// The host forgets the work done for another starbase too
			q.forget(func(i blocks.QueueItem) bool { return i.IsShipDesign() || needsStarbase(i) })
		}
		if q.base != nil {
			q.present = slices.DeleteFunc(q.present, item) // the host does the same
		} else if err := c.dequeue(planet, item); err != nil { // here it would build it for nothing
			return err
		}
	}
	if id.Starbase {
		return nil
	}
	for number, f := range c.fleets {
		delete(f.ships, id.Number)
		if total(f.ships) == 0 {
			delete(c.fleets, number)
		}
	}
	return nil
}

// dequeue writes the queue of a planet without some items, when it has any.
func (c *compiler) dequeue(planet int, item func(blocks.QueueItem) bool) error {
	q := c.queues[planet]
	if !slices.ContainsFunc(q.present, item) {
		return nil
	}
	q.present = slices.DeleteFunc(q.present, item)
	return c.file.Production(planet, q.present)
}

func itemOf(id game.DesignID) func(blocks.QueueItem) bool {
	number := id.Number
	if id.Starbase {
		number += firstStarbase
	}
	return func(i blocks.QueueItem) bool { return i.IsShipDesign() && i.ItemId == number }
}

func needsStarbase(i blocks.QueueItem) bool {
	if i.IsShipDesign() {
		return i.ItemId < firstStarbase
	}
	return i.ItemId >= blocks.ProductionItemPacketIronium && i.ItemId <= blocks.ProductionItemPacketMixed
}

// blueprint is a design as the files have it. The order file checks that the player can make it.
func blueprint(change *game.DesignChange) (orders.Design, error) {
	d := orders.Design{Name: change.Name, Hull: -1, Picture: change.Picture}
	for id := 0; data.GetHull(id) != nil; id++ {
		if data.GetHull(id).Name == change.Hull {
			d.Hull = id
		}
	}
	if d.Hull < 0 || data.IsStarbaseHull(d.Hull) != change.Starbase {
		return d, fmt.Errorf("%q is not a hull for this design", change.Hull)
	}
	for _, fitting := range change.Slots {
		part := orders.Part{Count: fitting.Count}
		if fitting.Count != 0 {
			kind, id, ok := partNamed(fitting.Part)
			if !ok {
				return d, fmt.Errorf("unknown part %q", fitting.Part)
			}
			part.Category, part.ID = kind, id
		}
		d.Parts = append(d.Parts, part)
	}
	return d, nil
}

func partNamed(name string) (kind uint16, id int, ok bool) {
	for _, k := range technologyKinds {
		if _, fits := partKinds[k.kind]; !fits {
			continue
		}
		for id := 1; ; id++ {
			if _, known := data.PartTech(k.kind, id); !known {
				break
			}
			if data.GetItemName(k.names, id) == name {
				return k.kind, id, true
			}
		}
	}
	return 0, 0, false
}
