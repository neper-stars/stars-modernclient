package rules

import (
	"errors"
	"fmt"
	"slices"

	"github.com/neper-stars/stars-modernclient/engine/game"
)

var (
	preys = []game.Prey{
		game.NoPrey, game.AnyPrey, game.Starbases, game.ArmedShips, game.BombersFreighters, game.UnarmedShips, game.FuelTransports, game.Freighters,
	}
	tactics = []game.Tactic{
		game.Disengage, game.DisengageIfChallenged, game.MinimizeDamageToSelf, game.MaximizeNetDamage, game.MaximizeDamageRatio, game.MaximizeDamage,
	}
	foes = []game.Foes{game.Nobody, game.Enemies, game.NeutralsAndEnemies, game.Everyone, game.OnePlayer}
)

// BattlePlans are those of a player. New ones go to the end of the list.
type BattlePlans struct {
	List  []game.BattlePlan
	Rules game.BattlePlanRules
}

// Find gives the place of a plan in the list.
func (b *BattlePlans) Find(id int) (int, error) {
	i := slices.IndexFunc(b.List, func(p game.BattlePlan) bool { return p.ID == id })
	if i < 0 {
		return 0, fmt.Errorf("no battle plan %d", id)
	}
	return i, nil
}

// Change does an order, and gives the place of the plan in the list.
func (b *BattlePlans) Change(change game.BattlePlanChange) (int, error) {
	if err := b.check(change.Strategy); err != nil {
		return 0, err
	}
	i, err := b.Find(change.ID)
	if err != nil {
		if len(b.List) >= b.Rules.Most {
			return 0, fmt.Errorf("more than %d battle plans", b.Rules.Most)
		}
		b.List = append(b.List, game.BattlePlan{ID: change.ID, Strategy: change.Strategy})
		return len(b.List) - 1, nil
	}
	if b.List[i].Permanent && b.List[i].Name != change.Name {
		return 0, fmt.Errorf("battle plan %q cannot be renamed", b.List[i].Name)
	}
	b.List[i].Strategy = change.Strategy
	return i, nil
}

// Delete does an order, and gives the place that the plan had. Its fleets get the plan before it.
func (b *BattlePlans) Delete(id int) (int, error) {
	i, err := b.Find(id)
	if err != nil {
		return 0, err
	}
	if b.List[i].Permanent || i == 0 {
		return 0, fmt.Errorf("battle plan %q cannot be deleted", b.List[i].Name)
	}
	b.List = slices.Delete(b.List, i, i+1)
	return i, nil
}

func (b *BattlePlans) check(s game.Strategy) error {
	if s.Name == "" || len(s.Name) > b.Rules.NameLength {
		return fmt.Errorf("a name of %d bytes, not from 1 to %d", len(s.Name), b.Rules.NameLength)
	}
	if !slices.Contains(preys, s.Primary) || !slices.Contains(preys, s.Secondary) {
		return fmt.Errorf("unknown target %q or %q", s.Primary, s.Secondary)
	}
	if !slices.Contains(tactics, s.Tactic) {
		return fmt.Errorf("unknown tactic %q", s.Tactic)
	}
	if !slices.Contains(foes, s.Attack) {
		return fmt.Errorf("unknown players to attack %q", s.Attack)
	}
	if (s.Attack == game.OnePlayer) != (s.Player != nil) {
		return errors.New("the player to attack is only for a plan against one player")
	}
	if s.Player != nil && !slices.Contains(b.Rules.Foes, *s.Player) {
		return fmt.Errorf("player %d cannot be attacked", *s.Player)
	}
	return nil
}

func (w *world) battlePlans() *BattlePlans {
	return &BattlePlans{List: w.BattlePlans, Rules: w.BattlePlanRules}
}

func (w *world) changeBattlePlan(change *game.BattlePlanChange) error {
	plans := w.battlePlans()
	if _, err := plans.Change(*change); err != nil {
		return err
	}
	w.BattlePlans = plans.List
	return nil
}

func (w *world) deleteBattlePlan(id int) error {
	plans := w.battlePlans()
	i, err := plans.Delete(id)
	if err != nil {
		return err
	}
	w.BattlePlans = plans.List
	for _, f := range w.fleets {
		if f.Orders.BattlePlan == id {
			f.Orders.BattlePlan = plans.List[i-1].ID
		}
	}
	return nil
}

func (w *world) useBattlePlan(use *game.PlanOfFleet) error {
	f, err := w.fleet(use.Fleet)
	if err != nil {
		return err
	}
	if _, err := w.battlePlans().Find(use.Plan); err != nil {
		return err
	}
	f.Orders.BattlePlan = use.Plan
	return nil
}
