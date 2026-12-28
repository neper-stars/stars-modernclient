package legacy

import (
	"errors"
	"fmt"
	"slices"

	"github.com/neper-stars/houston/blocks"
	"github.com/neper-stars/houston/orders"

	"github.com/neper-stars/stars-modernclient/engine/game"
	"github.com/neper-stars/stars-modernclient/engine/rules"
)

// The fields of technology, by their number in the files.
var fields = []game.TechField{
	game.Energy, game.Weapons, game.Propulsion, game.Construction, game.Electronics, game.Biotechnology,
}

// What the files have after the fields, for the next research.
var nextFields = append(slices.Clone(fields), game.SameField, game.LowestField)

// Compile writes the order file (.x) of a turn. It is marked as submitted.
//
// A server gives it orders that come from anywhere, so they are checked against the turn: the host trusts the order
// files, and even crashes with a route to a planet that does not exist.
//
// The registration of the player is left empty: stars-host ignores it. The original
// game would treat the player as a cheater.
func Compile(universe, turn []byte, list []game.Order) (file []byte, err error) {
	defer recoverInvalid(&err)
	r, _, _, err := open(universe, turn)
	if err != nil {
		return nil, err
	}
	f, err := orders.New(turn, orders.Registration{})
	if err != nil {
		return nil, fmt.Errorf("%w: turn: %w", ErrInvalidFile, err)
	}
	c := newCompiler(r, f)
	for i, o := range list {
		if err := c.add(o); err != nil {
			return nil, fmt.Errorf("%w: order %d: %w", game.ErrInvalidOrder, i+1, err)
		}
	}
	file, err = f.Bytes()
	if err != nil {
		return nil, fmt.Errorf("%w: %w", game.ErrInvalidOrder, err)
	}
	if err := orders.Check(file, turn); err != nil {
		return nil, fmt.Errorf("%w: %w", game.ErrInvalidOrder, err)
	}
	return file, nil
}

// compiler writes orders one by one. The fleets, the queues and the designs change with them.
type compiler struct {
	reader
	file   *orders.File
	fleets map[int]*squad
	// places are the targets of the present routes. The player may not see them any more.
	places  map[game.Target]orders.Target
	given   map[gift]int
	queues  map[int]*lines // by planet
	designs map[game.DesignID]game.Design
	plans   rules.BattlePlans
	// toOthers has the relations after the orders.
	toOthers game.Diplomacy
}

func newCompiler(r reader, f *orders.File) *compiler {
	c := &compiler{
		reader: r, file: f, fleets: map[int]*squad{}, places: map[game.Target]orders.Target{}, given: map[gift]int{},
		queues: map[int]*lines{}, designs: map[game.DesignID]game.Design{}, toOthers: r.diplomacy(),
	}
	c.addDesigns()
	c.addFleets()
	c.addBattlePlans()
	return c
}

func (c *compiler) add(o game.Order) error {
	set := 0
	for _, field := range []bool{
		o.Research != nil, o.Colonies != nil, o.Settings != nil, o.Production != nil, o.Route != nil,
		o.Rename != nil, o.Transfer != nil, o.Gift != nil, o.Ships != nil, o.Merge != nil, o.Design != nil, o.DeleteDesign != nil,
		o.BattlePlan != nil, o.DeleteBattlePlan != nil, o.UseBattlePlan != nil, o.Relation != nil, o.Message != nil, o.Detonate != nil,
	} {
		if field {
			set++
		}
	}
	if set != 1 {
		return fmt.Errorf("%d kinds of order instead of one that this version knows", set)
	}
	switch {
	case o.Research != nil:
		return c.research(o.Research)
	case o.Colonies != nil:
		return c.colonies(o.Colonies)
	case o.Settings != nil:
		return c.settings(o.Settings)
	case o.Production != nil:
		return c.production(o.Production)
	case o.Route != nil:
		return c.route(o.Route)
	case o.Rename != nil:
		if _, err := c.fleet(o.Rename.Fleet); err != nil {
			return err
		}
		return c.file.RenameFleet(o.Rename.Fleet, o.Rename.Name)
	case o.Transfer != nil:
		return c.transfer(o.Transfer)
	case o.Gift != nil:
		return c.gift(o.Gift)
	case o.Ships != nil:
		return c.moveShips(o.Ships)
	case o.Design != nil:
		return c.design(o.Design)
	case o.DeleteDesign != nil:
		return c.deleteDesign(*o.DeleteDesign)
	case o.BattlePlan != nil:
		return c.battlePlan(o.BattlePlan)
	case o.DeleteBattlePlan != nil:
		return c.deleteBattlePlan(*o.DeleteBattlePlan)
	case o.UseBattlePlan != nil:
		return c.useBattlePlan(o.UseBattlePlan)
	case o.Relation != nil:
		return c.relation(o.Relation)
	case o.Message != nil:
		return c.letter(o.Message)
	case o.Detonate != nil:
		return c.file.DetonateMinefield(o.Detonate.Minefield, o.Detonate.Detonating)
	default:
		return c.merge(o.Merge)
	}
}

func (c *compiler) research(r *game.Research) error {
	current := slices.Index(fields, r.Current)
	if current < 0 {
		return fmt.Errorf("unknown field of research %q", r.Current)
	}
	next := slices.Index(nextFields, r.Next)
	if next < 0 {
		return fmt.Errorf("unknown next field of research %q", r.Next)
	}
	return c.file.Research(r.Percent, current, next)
}

func (c *compiler) colonies(wanted *game.Colonies) error {
	items := make([]blocks.ZipProdQueueItem, 0, len(wanted.Items))
	for _, one := range wanted.Items {
		item, err := c.queueItem(one)
		if err != nil {
			return err
		}
		if !one.Auto {
			return fmt.Errorf("%q is not automatic", one.Kind)
		}
		if one.Count < 1 || one.Count > mostInLine {
			return fmt.Errorf("%d of %q", one.Count, one.Kind)
		}
		items = append(items, blocks.ZipProdQueueItem{ItemType: uint16(item.ItemId), Quantity: uint16(one.Count)}) //nolint:gosec // checked above
	}
	return c.file.NewColonies(wanted.ResearchGetsLeftovers, items)
}

// ownPlanet refuses the planets of others, and those that do not exist.
func (c *compiler) ownPlanet(id int) error {
	if p, ok := c.store.Planet(id); !ok || !c.mine(p.Owner) {
		return fmt.Errorf("planet %d is not one of the player", id)
	}
	return nil
}

func (c *compiler) planetExists(id int) error {
	if _, ok := c.store.Planet(id); !ok {
		return fmt.Errorf("planet %d does not exist", id)
	}
	return nil
}

func (c *compiler) settings(s *game.PlanetSettings) error {
	err := c.ownPlanet(s.Planet)
	settings := orders.PlanetSettings{LeftoverToResearch: s.ResearchGetsLeftovers, RouteTo: orders.NoPlanet, PacketTo: orders.NoPlanet}
	if s.Route != nil {
		err = errors.Join(err, c.planetExists(*s.Route))
		settings.RouteTo = *s.Route
	}
	if s.Packets != nil {
		err = errors.Join(err, c.planetExists(s.Packets.Planet))
		settings.PacketTo, settings.PacketWarp = s.Packets.Planet, s.Packets.Warp
	}
	if err != nil {
		return err
	}
	return c.file.Settings(s.Planet, settings)
}

// maxQueue is how many lines fit in the block of a queue.
const maxQueue = 255

func (c *compiler) production(q *game.Queue) error {
	if err := c.ownPlanet(q.Planet); err != nil {
		return err
	}
	if len(q.Items) > maxQueue {
		return fmt.Errorf("%d lines in a queue, more than %d", len(q.Items), maxQueue)
	}
	queue := c.queues[q.Planet]
	started := slices.Clone(queue.started)
	list := make([]blocks.QueueItem, 0, len(q.Items))
	for _, wanted := range q.Items {
		item, err := c.queueItem(wanted)
		if err != nil {
			return err
		}
		if id := (game.DesignID{Starbase: wanted.Kind == game.ProductStarbase, Number: wanted.Design}); item.IsShipDesign() &&
			!c.builds(queue, id) && !slices.ContainsFunc(queue.present, itemOf(id)) {
			return fmt.Errorf("planet %d cannot build the %s %d", q.Planet, wanted.Kind, wanted.Design)
		}
		same := slices.IndexFunc(started, func(s blocks.QueueItem) bool {
			product, auto := productOf(s.ItemId, s.IsShipDesign())
			return product == wanted.Product && auto == wanted.Auto
		})
		if same >= 0 {
			item.ItemId, item.CompletePercent = started[same].ItemId, started[same].CompletePercent
			started = slices.Delete(started, same, same+1)
		}
		list = append(list, item)
	}
	queue.present = list
	return c.file.Production(q.Planet, list)
}

func (c *compiler) queueItem(wanted game.QueueItem) (blocks.QueueItem, error) {
	item := blocks.QueueItem{Count: wanted.Count, ItemType: blocks.ProductionItemTypeStandard}
	switch wanted.Kind {
	case game.ProductShip, game.ProductStarbase:
		_, exists := c.designs[game.DesignID{Starbase: wanted.Kind == game.ProductStarbase, Number: wanted.Design}]
		item.ItemId, item.ItemType = wanted.Design, blocks.ProductionItemTypeCustom
		if wanted.Kind == game.ProductStarbase {
			item.ItemId += firstStarbase
		}
		if !exists || wanted.Auto {
			return item, fmt.Errorf("no such %s to build: design %d", wanted.Kind, wanted.Design)
		}
		return item, nil
	default:
		for id := range blocks.ProductionItemScanner + 1 {
			if product, auto := productOf(id, false); product == wanted.Product && auto == wanted.Auto && product.Kind != game.ProductUnknown {
				item.ItemId = id
				if product.Kind == game.ProductScanner { // the original orders this one, whatever the model
					item.ItemId = blocks.ProductionItemScanner
				}
				return item, nil
			}
		}
		return item, fmt.Errorf("unknown product %q (automatic: %t)", wanted.Kind, wanted.Auto)
	}
}
