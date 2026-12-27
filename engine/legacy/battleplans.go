package legacy

import (
	"cmp"
	"slices"

	"github.com/neper-stars/houston/blocks"
	"github.com/neper-stars/houston/data"
	"github.com/neper-stars/houston/orders"
	"github.com/neper-stars/houston/store"

	"github.com/neper-stars/stars-modernclient/engine/game"
	"github.com/neper-stars/stars-modernclient/engine/rules"
)

// What the files have as numbers, in their order.
var (
	preys = []game.Prey{
		blocks.TargetNone: game.NoPrey, blocks.TargetAny: game.AnyPrey, blocks.TargetStarbase: game.Starbases,
		blocks.TargetArmedShips: game.ArmedShips, blocks.TargetBombers: game.BombersFreighters, blocks.TargetUnarmedShips: game.UnarmedShips,
		blocks.TargetFuelTransports: game.FuelTransports, blocks.TargetFreighters: game.Freighters,
	}
	tactics = []game.Tactic{
		blocks.TacticDisengage: game.Disengage, blocks.TacticDisengageIfChallenged: game.DisengageIfChallenged,
		blocks.TacticMinimizeDamage: game.MinimizeDamageToSelf, blocks.TacticMaximizeNetDamage: game.MaximizeNetDamage,
		blocks.TacticMaximizeDamageRatio: game.MaximizeDamageRatio, blocks.TacticMaximizeDamage: game.MaximizeDamage,
	}
	// foes are before the numbers of the players.
	foes = [blocks.AttackPlayerBase]game.Foes{
		blocks.AttackNobody: game.Nobody, blocks.AttackEnemies: game.Enemies,
		blocks.AttackNeutralAndEnemies: game.NeutralsAndEnemies, blocks.AttackEveryone: game.Everyone,
	}
)

const (
	// mostBattlePlans is where the original stops copying them (BattlePlansDlg in battleui.c).
	mostBattlePlans      = 15
	battlePlanNameLength = 31
)

// battlePlans have the ID of the place where the host finds them.
func (r reader) battlePlans() []game.BattlePlan {
	list := []game.BattlePlan{}
	plans := slices.SortedFunc(slices.Values(r.store.BattlePlansByOwner(r.player.PlayerNumber)), func(a, b *store.BattlePlanEntity) int {
		return cmp.Compare(a.PlanId, b.PlanId)
	})
	for _, p := range plans {
		plan := game.BattlePlan{ID: p.PlanId, Permanent: p.PlanId == 0, Strategy: game.Strategy{
			Name: p.Name, Primary: preys[p.PrimaryTarget], Secondary: preys[p.SecondaryTarget], Tactic: tactics[p.Tactic],
			Attack: game.OnePlayer, DumpCargo: p.DumpCargo,
		}}
		if p.AttackWho < blocks.AttackPlayerBase {
			plan.Attack = foes[p.AttackWho]
		} else {
			player := p.AttackWho - blocks.AttackPlayerBase
			plan.Player = &player
		}
		list = append(list, plan)
	}
	return list
}

func (r reader) battlePlanRules() game.BattlePlanRules {
	limits := game.BattlePlanRules{Most: mostBattlePlans, NameLength: battlePlanNameLength, Foes: []int{}}
	for id := range int(r.store.PlayerCount) {
		if !r.mine(id) && !r.store.HasGameSetting(data.GameSettingSinglePlayer) {
			limits.Foes = append(limits.Foes, id)
		}
	}
	return limits
}

func (c *compiler) addBattlePlans() {
	c.plans = rules.BattlePlans{List: c.battlePlans(), Rules: c.battlePlanRules()}
	c.file.ForRepairedHost() // the orders are for stars-host
}

func (c *compiler) battlePlan(change *game.BattlePlanChange) error {
	number, err := c.plans.Change(*change)
	if err != nil {
		return err
	}
	plan := orders.BattlePlan{
		Name: change.Name, Tactic: slices.Index(tactics, change.Tactic), DumpCargo: change.DumpCargo,
		PrimaryTarget: slices.Index(preys, change.Primary), SecondaryTarget: slices.Index(preys, change.Secondary),
		AttackWho: slices.Index(foes[:], change.Attack),
	}
	if change.Player != nil {
		plan.AttackWho = blocks.AttackPlayerBase + *change.Player
	}
	return c.file.SetBattlePlan(number, plan)
}

// deleteBattlePlan leaves the fleets to the host.
func (c *compiler) deleteBattlePlan(id int) error {
	number, err := c.plans.Delete(id)
	if err != nil {
		return err
	}
	return c.file.DeleteBattlePlan(number)
}

func (c *compiler) useBattlePlan(use *game.PlanOfFleet) error {
	if _, err := c.fleet(use.Fleet); err != nil {
		return err
	}
	number, err := c.plans.Find(use.Plan)
	if err != nil {
		return err
	}
	return c.file.UseBattlePlan(use.Fleet, number)
}
