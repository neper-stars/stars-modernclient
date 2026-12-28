package main

import (
	"errors"
	"fmt"

	"github.com/neper-stars/houston/race"

	"github.com/neper-stars/stars-modernclient/engine/game"
)

// demolition makes the game of testdata/demolition: a Space Demolition player, whose first ships lay mines at home.
func (w world) demolition() error {
	const sapper = 0
	long := 5
	err := w.create("Demolition", [players]player{
		sapper: {singular: "Sapper", plural: "Sappers", trait: race.PRTSpaceDemolition, growth: 13},
		1:      {singular: "Neighbor", plural: "Neighbors", trait: race.PRTJackOfAllTrades, growth: 13},
	})
	if err != nil {
		return err
	}
	turn, err := w.turn(sapper)
	if err != nil {
		return err
	}
	given := [players][]game.Order{}
	for _, f := range turn.Fleets {
		if f.Owner == sapper && f.Orders.Mines > 0 {
			given[sapper] = append(given[sapper], game.Order{Route: &game.Route{Fleet: f.Number, Here: &game.Task{Kind: game.TaskLayMines, Years: &long}}})
		}
	}
	if len(given[sapper]) == 0 {
		return errors.New("no fleet lays mines")
	}
	if err := w.play(given); err != nil {
		return err
	}
	for range 4 {
		if err := w.play([players][]game.Order{}); err != nil {
			return err
		}
	}
	if turn, err = w.turn(sapper); err != nil {
		return err
	}
	for _, m := range turn.Minefields {
		fmt.Println(turn.Year, m.Type, m.Mines)
	}
	return nil
}
