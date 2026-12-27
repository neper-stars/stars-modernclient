//go:build js && wasm

// Command wasm gives the engine to the page, as the global object starsEngine.
//
// Turns and orders are JSON strings. The functions of starsEngine.legacy also
// take or return the files of the original game, as Uint8Array; they will
// disappear with package legacy. All functions return {ok: value} or {error: {code, message}}, and never throw.
package main

import (
	"encoding/json"
	"errors"
	"fmt"
	"syscall/js"

	"github.com/neper-stars/stars-modernclient/engine/game"
	"github.com/neper-stars/stars-modernclient/engine/rules"
)

var errNoTurn = errors.New("no turn is open")

// opened is the turn that preview works with: it is large, so the page only gives it once.
var opened *game.Turn

var functions = map[string]any{
	// open(turn as JSON) is needed before preview
	"open": function(1, func(args []js.Value) (any, error) {
		opened = nil
		turn := &game.Turn{}
		if err := json.Unmarshal([]byte(args[0].String()), turn); err != nil {
			return nil, err
		}
		if turn.Schema != game.Schema {
			return nil, fmt.Errorf("the turn has version %d of the data, and the engine reads version %d", turn.Schema, game.Schema)
		}
		opened = turn
		return nil, nil
	}),
	// preview(orders as JSON) gives what they change in the open turn, as JSON
	"preview": function(1, func(args []js.Value) (any, error) {
		if opened == nil {
			return nil, errNoTurn
		}
		list, err := orders(args[0])
		if err != nil {
			return nil, err
		}
		changes, err := rules.Preview(opened, list)
		if err != nil {
			return nil, err
		}
		out, err := json.Marshal(changes)
		return string(out), err
	}),
	// plot(orders as JSON, route as JSON, leg, in a hurry) gives this route with the best warp for one of its legs, as JSON
	"plot": function(4, func(args []js.Value) (any, error) {
		if opened == nil {
			return nil, errNoTurn
		}
		list, err := orders(args[0])
		if err != nil {
			return nil, err
		}
		var route game.Route
		if err := json.Unmarshal([]byte(args[1].String()), &route); err != nil {
			return nil, fmt.Errorf("%w: %w", game.ErrInvalidOrder, err)
		}
		plotted, err := rules.Plot(opened, list, route, args[2].Int(), args[3].Bool())
		if err != nil {
			return nil, err
		}
		out, err := json.Marshal(plotted)
		return string(out), err
	}),
	// design(blueprint as JSON) gives what a ship or a starbase would be able to do, finished or not, as JSON
	"design": function(1, func(args []js.Value) (any, error) {
		if opened == nil {
			return nil, errNoTurn
		}
		var blueprint game.Blueprint
		if err := json.Unmarshal([]byte(args[0].String()), &blueprint); err != nil {
			return nil, fmt.Errorf("%w: %w", game.ErrInvalidOrder, err)
		}
		design, err := rules.NewWorkshop(opened.Technologies, opened.DesignRules).Design(blueprint)
		if err != nil {
			return nil, err
		}
		design.Owner = opened.Player
		out, err := json.Marshal(design)
		return string(out), err
	}),
}

// errorCodes tell the page what an error is, or nothing.
var errorCodes = []func(error) string{
	func(err error) string {
		if errors.Is(err, game.ErrInvalidOrder) {
			return "invalid-order"
		}
		return ""
	},
}

func main() {
	js.Global().Set("starsEngine", js.ValueOf(functions))
	select {} // the functions only work while the program runs
}

func orders(value js.Value) ([]game.Order, error) {
	var list []game.Order
	if err := json.Unmarshal([]byte(value.String()), &list); err != nil {
		return nil, fmt.Errorf("%w: %w", game.ErrInvalidOrder, err)
	}
	return list, nil
}

func function(arity int, f func(args []js.Value) (any, error)) js.Func {
	return js.FuncOf(func(_ js.Value, args []js.Value) (result any) {
		// Whatever happens, the engine must survive the call.
		defer func() {
			if r := recover(); r != nil {
				result = failure("internal", fmt.Sprint(r))
			}
		}()
		if len(args) != arity {
			return failure("internal", fmt.Sprintf("%d arguments instead of %d", len(args), arity))
		}
		value, err := f(args)
		if err != nil {
			return failure(code(err), err.Error())
		}
		return map[string]any{"ok": value}
	})
}

func code(err error) string {
	for _, known := range errorCodes {
		if name := known(err); name != "" {
			return name
		}
	}
	return "internal"
}

func failure(code, message string) map[string]any {
	return map[string]any{"error": map[string]any{"code": code, "message": message}}
}
