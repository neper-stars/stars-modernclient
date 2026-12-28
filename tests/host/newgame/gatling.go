package main

import (
	"fmt"

	"github.com/neper-stars/houston/race"

	"github.com/neper-stars/stars-modernclient/engine/game"
)

const (
	shielded = iota
	gunner
)

// warship is a free number, for the designs of both.
const warship = 9

const cruise = 6 // warp

// gatling makes the game of testdata/battle-regeneration: warships with Regenerating Shields attack a homeworld
// whose ships have guns that hit all the tokens around.
func (w world) gatling() error {
	err := w.create("Gatling", [players]player{
		shielded: {singular: "Shield", plural: "Shields", trait: race.PRTJackOfAllTrades, others: []int{race.LRTRegeneratingShields}, growth: 13},
		gunner:   {singular: "Gunner", plural: "Gunners", trait: race.PRTInnerStrength, growth: 13},
	})
	if err != nil {
		return err
	}
	if err := w.grow(game.Construction); err != nil {
		return err
	}
	if err := w.study([players][]need{
		shielded: {{game.Energy, 3}, {game.Construction, 6}},
		gunner:   {{game.Weapons, 5}, {game.Construction, 3}},
	}); err != nil {
		return err
	}

	designs := [players]game.Blueprint{
		shielded: {Name: "Regenerator", Hull: "Frigate", Slots: []game.Fitting{
			{Part: "Quick Jump 5", Count: 1}, {}, {Part: "X-Ray Laser", Count: 3}, {Part: "Cow-hide Shield", Count: 2},
		}},
		gunner: {Name: "Gatling", Hull: "Destroyer", Slots: []game.Fitting{
			{Part: "Quick Jump 5", Count: 1}, {Part: "Mini Gun", Count: 1}, {Part: "Mini Gun", Count: 1}, {Part: "Mini Gun", Count: 1}, {Part: "Tritanium", Count: 2}, {}, {},
		}},
	}
	// Two fleets of the first one: two tokens to hit at once
	ships := [players][]int{shielded: {3, 3}, gunner: {4}}
	given := [players][]game.Order{}
	homes := [players]game.Planet{}
	for player := range given {
		turn, err := w.turn(player)
		if err != nil {
			return err
		}
		homes[player] = home(turn)
		id := game.DesignID{Number: warship}
		items := []game.QueueItem{}
		for _, count := range ships[player] {
			items = append(items, game.QueueItem{Product: game.Product{Kind: game.ProductShip, Design: warship}, Count: count})
		}
		given[player] = []game.Order{
			{Research: &game.Research{Percent: 0, Current: game.Energy, Next: game.SameField}},
			{Relation: &game.Relationship{Player: 1 - player, Relation: game.Enemy}},
			{Design: &game.DesignChange{DesignID: id, Blueprint: designs[player]}},
			{Production: &game.Queue{Planet: homes[player].ID, Items: items}},
		}
	}
	if err := w.play(given); err != nil {
		return err
	}
	return w.attack(homes[gunner], ships)
}

// attack waits for the ships of both, sends those with shields to the homeworld of the other, and lasts until they fight.
func (w world) attack(target game.Planet, ships [players][]int) error {
	there := game.Target{Kind: game.TargetPlanet, Number: target.ID, Point: target.Point}
	sent := false
	for range patience {
		given, ready := [players][]game.Order{}, true
		for player := range given {
			turn, err := w.turn(player)
			if err != nil {
				return err
			}
			if len(turn.Battles) > 0 {
				fmt.Println(turn.Year, "a battle with", len(turn.Battles[0].Phases), "phases")
				return nil
			}
			missing := 0
			for _, count := range ships[player] {
				missing += count
			}
			for _, f := range turn.Fleets {
				if f.Owner != player || f.Composition[0].Design != warship {
					continue
				}
				missing -= f.Ships
				if player == shielded && !sent {
					given[player] = append(given[player], game.Order{Route: &game.Route{Fleet: f.Number, Legs: []game.Leg{{To: there, Warp: cruise}}}})
				}
			}
			ready = ready && missing == 0
		}
		if ready {
			sent = true
		} else {
			given = [players][]game.Order{}
		}
		if err := w.play(given); err != nil {
			return err
		}
	}
	return errTooLong
}
