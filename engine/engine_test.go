package engine_test

import (
	"bytes"
	"encoding/json"
	"flag"
	"os"
	"path/filepath"
	"testing"

	"github.com/neper-stars/houston/blocks"
	"github.com/neper-stars/houston/parser"
	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"github.com/neper-stars/stars-modernclient/engine"
)

var update = flag.Bool("update", false, "write the example that the tests of the interface read")

func read(t *testing.T, elem ...string) []byte {
	t.Helper()
	data, err := os.ReadFile(filepath.Join(append([]string{"..", "testdata"}, elem...)...))
	require.NoError(t, err)
	return data
}

func TestLoad(t *testing.T) {
	turn, err := engine.Load(read(t, "map", "game.xy"), read(t, "map", "game.m1"))
	require.NoError(t, err)
	assert.Equal(t, "Minefield01", turn.Game)
	assert.Equal(t, 2480, turn.Year)
	assert.Equal(t, 0, turn.Player)
	assert.Len(t, turn.Planets, 32)
	assert.Len(t, turn.Fleets, 14)
	owned := 0
	for _, p := range turn.Planets {
		assert.NotEmpty(t, p.Name)
		if p.Owner != nil && *p.Owner == turn.Player {
			owned++
		}
	}
	assert.Equal(t, 13, owned)
}

// The decoders in Elm are tested with this example: both sides must agree on it.
func TestExample(t *testing.T) {
	turn, err := engine.Load(read(t, "map", "game.xy"), read(t, "map", "game.m1"))
	require.NoError(t, err)
	got, err := json.Marshal(turn)
	require.NoError(t, err)
	// Inside an Elm module, because elm-test cannot read files
	module := "module Example exposing (turn)\n\n{-| Written by `mise r test:example`. Do not edit.\n-}\n\n\nturn : String\nturn =\n    \"\"\"" +
		string(bytes.ReplaceAll(got, []byte(`\`), []byte(`\\`))) + "\"\"\"\n"
	path := filepath.Join("..", "web", "tests", "Example.elm")
	if *update {
		require.NoError(t, os.WriteFile(path, []byte(module), 0o600))
	}
	want, err := os.ReadFile(path)
	require.NoError(t, err)
	assert.Equal(t, string(want), module, "the JSON changed: run `mise r test:example`, and check the decoders")
}

func TestLoadErrors(t *testing.T) {
	universe, turn := read(t, "map", "game.xy"), read(t, "map", "game.m1")
	t.Run("swapped files", func(t *testing.T) {
		_, err := engine.Load(turn, universe)
		assert.ErrorIs(t, err, engine.ErrInvalidFile)
	})
	t.Run("empty", func(t *testing.T) {
		_, err := engine.Load(nil, nil)
		assert.ErrorIs(t, err, engine.ErrInvalidFile)
	})
	t.Run("another game", func(t *testing.T) {
		_, err := engine.Load(universe, read(t, "engine", "game.m1"))
		assert.ErrorIs(t, err, engine.ErrOtherGame)
	})
	t.Run("damaged files never panic", func(*testing.T) {
		for size := range turn {
			_, _ = engine.Load(universe, turn[:size])
		}
		for i := range turn {
			damaged := bytes.Clone(turn)
			damaged[i] ^= 0xFF
			_, _ = engine.Load(universe, damaged)
		}
	})
}

func TestCompile(t *testing.T) {
	turn := read(t, "engine", "game.m1")
	x, err := engine.Compile(turn, []engine.Order{{Research: &engine.Research{Percent: 42, Current: 1, Next: 7}}}, nil)
	require.NoError(t, err)

	list, err := parser.FileData(x).BlockList()
	require.NoError(t, err)
	header, ok := list[0].(blocks.FileHeader)
	require.True(t, ok)
	assert.True(t, header.TurnSubmitted())
	var research []blocks.ResearchChangeBlock
	for _, b := range list {
		if r, ok := b.(blocks.ResearchChangeBlock); ok {
			research = append(research, r)
		}
	}
	require.Len(t, research, 1)
	assert.Equal(t, 42, research[0].BudgetPercent)
	assert.Equal(t, 1, research[0].CurrentField)
	assert.Equal(t, 7, research[0].NextField)
}

func TestCompileErrors(t *testing.T) {
	turn := read(t, "engine", "game.m1")
	_, err := engine.Compile(turn, []engine.Order{{Research: &engine.Research{Percent: 101}}}, nil)
	assert.ErrorIs(t, err, engine.ErrInvalidOrder)
	_, err = engine.Compile(turn, []engine.Order{{}}, nil)
	assert.ErrorIs(t, err, engine.ErrInvalidOrder)
	_, err = engine.Compile(read(t, "engine", "game.xy"), nil, nil)
	assert.ErrorIs(t, err, engine.ErrInvalidFile)
	_, err = engine.Compile(turn, nil, turn)
	assert.ErrorIs(t, err, engine.ErrInvalidFile, "a turn file has no registration")
}
