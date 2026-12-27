package rules_test

import (
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"github.com/neper-stars/stars-modernclient/engine/game"
	"github.com/neper-stars/stars-modernclient/engine/rules"
)

func TestBattlePlans(t *testing.T) {
	strategy := func(name string) game.Strategy {
		return game.Strategy{Name: name, Primary: game.ArmedShips, Secondary: game.AnyPrey, Tactic: game.MaximizeDamage, Attack: game.Enemies}
	}
	set := func(id int, s game.Strategy) game.Order {
		return game.Order{BattlePlan: &game.BattlePlanChange{ID: id, Strategy: s}}
	}
	use := func(fleet, plan int) game.Order {
		return game.Order{UseBattlePlan: &game.PlanOfFleet{Fleet: fleet, Plan: plan}}
	}
	remove := func(id int) game.Order { return game.Order{DeleteBattlePlan: &id} }

	turn := small()
	turn.BattlePlanRules = game.BattlePlanRules{Most: 4, NameLength: 10, Foes: []int{1}}
	turn.BattlePlans = []game.BattlePlan{
		{ID: 0, Strategy: strategy("Default"), Permanent: true}, {ID: 1, Strategy: strategy("Sniper")}, {ID: 2, Strategy: strategy("Chicken")},
	}
	turn.Fleets[0].Orders.BattlePlan, turn.Fleets[1].Orders.BattlePlan = 1, 2

	raid := strategy("Raid")
	raid.Attack, raid.Player = game.OnePlayer, to(1)
	split := game.Order{Ships: &game.ShipTransfer{From: 0, To: 2, Ships: []game.Moved{{Design: freighter, Ships: 1}}}}
	changes := preview(t, turn, set(7, raid), use(0, 7), split, remove(2), set(2, strategy("New")))
	names := []string{}
	for _, p := range changes.BattlePlans {
		names = append(names, p.Name)
	}
	assert.Equal(t, []string{"Default", "Sniper", "Raid", "New"}, names)
	plans := map[int]int{}
	for _, f := range changes.Fleets {
		plans[f.Number] = f.Orders.BattlePlan
	}
	assert.Equal(t, map[int]int{0: 7, 1: 1, 2: 7}, plans, "a new fleet has the plan of the old one, and those of a deleted plan the one before")
	assert.Len(t, turn.BattlePlans, 3, "the turn stays as it is")
	assert.Equal(t, "Chicken", turn.BattlePlans[2].Name)

	wrong := func(change func(*game.Strategy)) game.Order {
		s := strategy("Wrong")
		change(&s)
		return set(1, s)
	}
	for name, order := range map[string]game.Order{
		"no name":           wrong(func(s *game.Strategy) { s.Name = "" }),
		"long name":         wrong(func(s *game.Strategy) { s.Name = "Destruction" }),
		"unknown target":    wrong(func(s *game.Strategy) { s.Primary = "moons" }),
		"unknown second":    wrong(func(s *game.Strategy) { s.Secondary = "" }),
		"unknown tactic":    wrong(func(s *game.Strategy) { s.Tactic = "ram" }),
		"unknown foes":      wrong(func(s *game.Strategy) { s.Attack = "friends" }),
		"itself":            wrong(func(s *game.Strategy) { s.Attack, s.Player = game.OnePlayer, to(0) }),
		"no player":         wrong(func(s *game.Strategy) { s.Attack = game.OnePlayer }),
		"player for all":    wrong(func(s *game.Strategy) { s.Player = to(1) }),
		"renames default":   set(0, strategy("Mine")),
		"deletes default":   remove(0),
		"deletes nothing":   remove(5),
		"no such plan":      use(0, 5),
		"plan of no fleet":  use(9, 0),
		"changes default's": set(0, game.Strategy{Name: "Default"}),
	} {
		_, err := rules.Preview(turn, []game.Order{order})
		require.ErrorIs(t, err, game.ErrInvalidOrder, name)
	}
	_, err := rules.Preview(turn, []game.Order{set(3, raid), set(4, raid)})
	require.ErrorIs(t, err, game.ErrInvalidOrder, "too many")
	preview(t, turn, set(0, strategy("Default")))
}
