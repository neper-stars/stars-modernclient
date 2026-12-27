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
	"github.com/neper-stars/stars-modernclient/engine/legacy"
)

func main() {
	js.Global().Set("starsEngine", js.ValueOf(map[string]any{"legacy": map[string]any{
		// load(map, turn, history or null) gives the turn as JSON
		"load": function(3, func(args []js.Value) (any, error) {
			var history []byte
			if !args[2].IsNull() {
				history = goBytes(args[2])
			}
			turn, err := legacy.Load(goBytes(args[0]), goBytes(args[1]), history)
			if err != nil {
				return nil, err
			}
			out, err := json.Marshal(turn)
			return string(out), err
		}),
		// compile(map, turn, orders as JSON) gives the order file
		"compile": function(3, func(args []js.Value) (any, error) {
			var list []game.Order
			if err := json.Unmarshal([]byte(args[2].String()), &list); err != nil {
				return nil, fmt.Errorf("%w: %w", game.ErrInvalidOrder, err)
			}
			file, err := legacy.Compile(goBytes(args[0]), goBytes(args[1]), list)
			if err != nil {
				return nil, err
			}
			return jsBytes(file), nil
		}),
	}}))
	select {} // the functions only work while the program runs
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
	switch {
	case errors.Is(err, legacy.ErrOtherGame):
		return "other-game"
	case errors.Is(err, game.ErrInvalidOrder):
		return "invalid-order"
	case errors.Is(err, legacy.ErrInvalidFile):
		return "invalid-file"
	default:
		return "internal"
	}
}

func failure(code, message string) map[string]any {
	return map[string]any{"error": map[string]any{"code": code, "message": message}}
}

func goBytes(v js.Value) []byte {
	b := make([]byte, v.Get("length").Int())
	js.CopyBytesToGo(b, v)
	return b
}

func jsBytes(b []byte) js.Value {
	a := js.Global().Get("Uint8Array").New(len(b))
	js.CopyBytesToJS(a, b)
	return a
}
