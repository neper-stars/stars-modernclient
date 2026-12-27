package host_test

import (
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"github.com/neper-stars/stars-modernclient/engine/game"
	"github.com/neper-stars/stars-modernclient/engine/rules"
)

func TestBattlePlans(t *testing.T) {
	p := newParty(t, "engine")
	before := p.turn(t)
	require.Len(t, before.BattlePlans, 5)
	assert.Equal(t, []int{1}, before.BattlePlanRules.Foes, "two humans play")
	set := func(id int, s game.Strategy) game.Order {
		return game.Order{BattlePlan: &game.BattlePlanChange{ID: id, Strategy: s}}
	}
	use := func(fleet, plan int) game.Order {
		return game.Order{UseBattlePlan: &game.PlanOfFleet{Fleet: fleet, Plan: plan}}
	}
	remove := func(id int) game.Order { return game.Order{DeleteBattlePlan: &id} }
	raid := game.Strategy{
		Name: "Raid", Primary: game.Freighters, Secondary: game.UnarmedShips, Tactic: game.DisengageIfChallenged,
		Attack: game.OnePlayer, Player: to(1), DumpCargo: true,
	}
	hide := game.Strategy{Name: "Hide", Primary: game.NoPrey, Secondary: game.NoPrey, Tactic: game.Disengage, Attack: game.Nobody}
	peace := before.BattlePlans[0].Strategy
	peace.Attack, peace.Player, peace.Tactic = game.OnePlayer, to(1), game.MinimizeDamageToSelf

	orders := []game.Order{
		use(freighter, 4), // Chicken, that gets the number 3
		use(miner, 2),     // Max-Defense, that is deleted
		set(9, raid), use(destroyer, 9),
		remove(2),
		set(2, hide), use(scout, 2),
		set(0, peace),
	}
	expected, err := rules.Preview(before, orders)
	require.NoError(t, err)
	after := p.play(t, orders...)

	// Only the IDs are others
	strategies := func(list []game.BattlePlan) []game.Strategy {
		all := []game.Strategy{}
		for _, plan := range list {
			all = append(all, plan.Strategy)
		}
		return all
	}
	assert.Equal(t, strategies(expected.BattlePlans), strategies(after.BattlePlans))
	require.Len(t, after.BattlePlans, 6)
	name := func(list []game.BattlePlan, f *game.Fleet) string {
		require.NotNil(t, f)
		for _, plan := range list {
			if plan.ID == f.Orders.BattlePlan {
				return plan.Name
			}
		}
		return ""
	}
	for _, f := range expected.Fleets {
		assert.Equal(t, name(expected.BattlePlans, &f), name(after.BattlePlans, fleet(after, f.Number)), f.Name)
	}
	for number, plan := range map[int]string{
		freighter: "Chicken", miner: "Kill Starbase", destroyer: "Raid", scout: "Hide", armedProbe: "Default",
	} {
		assert.Equal(t, plan, name(after.BattlePlans, fleet(after, number)))
	}

	// As many as the original allows
	full := []game.Order{}
	for id := range after.BattlePlanRules.Most - len(after.BattlePlans) {
		full = append(full, set(20+id, raid))
	}
	assert.Len(t, p.play(t, full...).BattlePlans, after.BattlePlanRules.Most)
}
