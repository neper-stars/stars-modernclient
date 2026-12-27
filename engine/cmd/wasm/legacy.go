//go:build js && wasm && !neper

package main

import (
	"encoding/json"
	"errors"
	"syscall/js"

	"github.com/neper-stars/stars-modernclient/engine/legacy"
)

// The page of neper never sees these files: its engine is built with the tag neper, without this.
func init() {
	errorCodes = append(errorCodes, func(err error) string {
		switch {
		case errors.Is(err, legacy.ErrOtherGame):
			return "other-game"
		case errors.Is(err, legacy.ErrInvalidFile):
			return "invalid-file"
		default:
			return ""
		}
	})
	functions["legacy"] = map[string]any{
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
			list, err := orders(args[2])
			if err != nil {
				return nil, err
			}
			file, err := legacy.Compile(goBytes(args[0]), goBytes(args[1]), list)
			if err != nil {
				return nil, err
			}
			return jsBytes(file), nil
		}),
	}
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
