package main

import (
	"errors"
	"fmt"

	"github.com/neper-stars/houston/blocks"
	"github.com/neper-stars/houston/data"
	"github.com/neper-stars/houston/orders"
	"github.com/neper-stars/houston/race"

	"github.com/neper-stars/stars-modernclient/engine/game"
)

const (
	thief = iota
	traveler
)

// scannerDesign is a free number, for the ship with the scanner.
const scannerDesign = 9

// thief makes the game of testdata/thief: a Super Stealth player, who has the scanner that shows the cargo of others, visits
// an Interstellar Traveler, who has two planets with stargates.
func (w world) thief() error {
	err := w.create("Thief", [players]player{
		thief:    {singular: "Thief", plural: "Thieves", trait: race.PRTSuperStealth, growth: 13},
		traveler: {singular: "Traveler", plural: "Travelers", trait: race.PRTInterstellarTraveler, growth: 13},
	})
	if err != nil {
		return err
	}
	if err := w.grow(game.Biotechnology); err != nil {
		return err
	}
	if err := w.study([players][]need{thief: {{game.Energy, 4}, {game.Biotechnology, 4}}}); err != nil {
		return err
	}

	// The traveler lets the thief use the stargates
	parts := []orders.Part{
		{Category: blocks.ItemCategoryEngine, ID: data.EngineQuickJump5, Count: 1},
		{Category: blocks.ItemCategoryScanner, ID: data.ScannerPickPocket, Count: 1},
	}
	if err := errors.Join(
		w.special(thief, func(f *orders.File) error {
			return f.CreateDesign(scannerDesign, orders.Design{Name: "Pickpocket", Hull: data.HullSmallFreighter, Parts: parts})
		}),
		w.special(traveler, func(f *orders.File) error { return f.Relations([]int{1, 0}) }),
	); err != nil {
		return err
	}
	if err := w.next(); err != nil {
		return err
	}
	return w.visit()
}

// load gives the traveler something to steal.
func (w world) load(from game.Planet) error {
	turn, err := w.turn(traveler)
	if err != nil {
		return err
	}
	for _, f := range turn.Fleets {
		if f.Owner == traveler && f.Orders.CargoCapacity > 200 {
			with := game.Target{Kind: game.TargetPlanet, Number: from.ID, Point: from.Point}
			cargo := game.Cargo{Minerals: game.Minerals{Ironium: 100}, Colonists: 500}
			return w.play([players][]game.Order{traveler: {{Transfer: &game.CargoTransfer{Fleet: f.Number, With: with, Load: cargo}}}})
		}
	}
	return errors.New("the traveler has no freighter")
}

// visit builds the ship and lasts until it is at the homeworld of the traveler.
func (w world) visit() error {
	theirs, err := w.turn(traveler)
	if err != nil {
		return err
	}
	mine, err := w.turn(thief)
	if err != nil {
		return err
	}
	there := home(theirs)
	to := game.Target{Kind: game.TargetPlanet, Number: there.ID, Point: there.Point}
	ship := game.QueueItem{Product: game.Product{Kind: game.ProductShip, Design: scannerDesign}, Count: 2}
	given := [players][]game.Order{thief: {
		{Research: &game.Research{Percent: 0, Current: game.Energy, Next: game.SameField}},
		{Production: &game.Queue{Planet: home(mine).ID, Items: []game.QueueItem{ship}}},
	}}
	for range patience {
		if err := w.play(given); err != nil {
			return err
		}
		given = [players][]game.Order{}
		if mine, err = w.turn(thief); err != nil {
			return err
		}
		for _, f := range mine.Fleets {
			if f.Owner != thief || f.Composition[0].Design != scannerDesign {
				continue
			}
			if f.Point == there.Point {
				fmt.Println(mine.Year, "the thief is there")
				return w.load(there)
			}
			if len(f.Route) == 0 {
				given[thief] = append(given[thief], game.Order{Route: &game.Route{Fleet: f.Number, Legs: []game.Leg{{To: to, Warp: 6}}}})
			}
		}
	}
	return errTooLong
}
