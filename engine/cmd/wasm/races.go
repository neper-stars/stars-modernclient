//go:build js && wasm && races

package main

import (
	"encoding/json"
	"syscall/js"

	"github.com/neper-stars/stars-modernclient/engine/legacy"
)

// The race builder is only for the lobby of neper: its engine is built with the tag races.
// These functions take and return JSON. A race file is a string in base 64 there.
func init() {
	functions["races"] = map[string]any{
		// check(config) gives the points, the problems and the traits
		"check": answer(func(config legacy.RaceConfig) (legacy.RaceCheck, error) {
			return legacy.CheckRace(config), nil
		}),
		// template(name) gives a config
		"template": answer(legacy.RaceTemplate),
		// read(file) gives the config with which it was made
		"read": answer(legacy.ReadRace),
		// make(config) gives a file
		"make": answer(legacy.MakeRace),
	}
}

func answer[Q, A any](f func(Q) (A, error)) js.Func {
	return function(1, func(args []js.Value) (any, error) {
		var question Q
		if err := json.Unmarshal([]byte(args[0].String()), &question); err != nil {
			return nil, err
		}
		value, err := f(question)
		if err != nil {
			return nil, err
		}
		out, err := json.Marshal(value)
		return string(out), err
	})
}
