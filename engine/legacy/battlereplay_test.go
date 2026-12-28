package legacy_test

import (
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"github.com/neper-stars/stars-modernclient/engine/game"
	"github.com/neper-stars/stars-modernclient/engine/legacy"
)

// The numbers are those of the screenshots of the original in testdata/scenario-message/event/battle of houston.
func TestBattleReplay(t *testing.T) {
	type phase struct {
		number, round int // from 1, as displayed
		actor         string
		square        game.Square
		state         game.TokenState // of the actor
		target        string
		shields       int
		armor         int
		killed        int
		deflected     game.Deflected
	}
	tests := []struct {
		folder         string
		phases, rounds int
		want           []phase
	}{
		{"battle", 68, 16, []phase{
			{number: 2, round: 1, actor: "Cruiser", square: game.Square{X: 2, Y: 5}, state: game.TokenState{Ships: 1, Armor: 975, Shields: 100}},
			{number: 13, round: 2, actor: "Super-Fuel Xport", square: game.Square{X: 1, Y: 7}, state: game.TokenState{Ships: 1, Armor: 12}},
			{number: 23, round: 3, actor: "Armed Probe", square: game.Square{X: 4, Y: 6}, state: game.TokenState{Ships: 1, Armor: 16, Damaged: 1, Damage: 20}, target: "Armed Probe", armor: 12, killed: 1},
			{number: 30, round: 4, actor: "Stalwart Defender", square: game.Square{X: 7, Y: 6}, state: game.TokenState{Ships: 1, Armor: 267, Damaged: 1, Damage: 3}, target: "Armed Probe", deflected: game.AllDeflected},
			{number: 41, round: 6, actor: "Stalwart Defender", square: game.Square{X: 8, Y: 7}, state: game.TokenState{Ships: 1, Armor: 267, Damaged: 1, Damage: 3}, target: "Armed Probe", armor: 12, killed: 1},
		}},
		{"battle-shields", 61, 11, []phase{
			{number: 2, round: 1, actor: "Cruiser", square: game.Square{X: 2, Y: 5}, state: game.TokenState{Ships: 1, Armor: 966, Shields: 100, Damaged: 1, Damage: 1}},
			{number: 9, round: 1, actor: "Stalwart Defender", square: game.Square{X: 7, Y: 5}, state: game.TokenState{Ships: 1, Armor: 215, Damaged: 1, Damage: 22}, target: "Cruiser", shields: 2, armor: 2},
			{number: 12, round: 2, actor: "Cruiser", square: game.Square{X: 3, Y: 4}, state: game.TokenState{Ships: 1, Armor: 964, Shields: 98, Damaged: 1, Damage: 1}, target: "Stalwart Defender", armor: 4},
			{number: 17, round: 3, actor: "Stalwart Defender", square: game.Square{X: 7, Y: 5}, state: game.TokenState{Ships: 1, Armor: 211, Damaged: 1, Damage: 23}, target: "Cruiser", deflected: game.AllDeflected},
			{number: 28, round: 5, actor: "Cruiser", square: game.Square{X: 5, Y: 3}, state: game.TokenState{Ships: 1, Armor: 960, Shields: 94, Damaged: 1, Damage: 1}, target: "Stalwart Defender", armor: 28},
			{number: 36, round: 6, actor: "Stalwart Defender", square: game.Square{X: 6, Y: 4}, state: game.TokenState{Ships: 1, Armor: 143, Damaged: 1, Damage: 48}, target: "Cruiser", shields: 16},
			{number: 52, round: 9, actor: "Cruiser", square: game.Square{X: 8, Y: 5}, state: game.TokenState{Ships: 1, Armor: 958, Shields: 32, Damaged: 1, Damage: 1}, target: "Stalwart Defender", armor: 28},
			{number: 60, round: 10, actor: "Stalwart Defender", square: game.Square{X: 7, Y: 4}, state: game.TokenState{Ships: 1, Armor: 1, Damaged: 1, Damage: 99}, target: "Cruiser", armor: 4},
			{number: 61, round: 11, actor: "Cruiser", square: game.Square{X: 7, Y: 4}, state: game.TokenState{Ships: 1, Armor: 952, Damaged: 1, Damage: 2}, target: "Stalwart Defender", armor: 1, killed: 1},
		}},
	}
	for _, tt := range tests {
		t.Run(tt.folder, func(t *testing.T) {
			turn, err := legacy.Load(read(t, tt.folder, "game.xy"), read(t, tt.folder, "game.m1"), nil)
			require.NoError(t, err)
			require.Len(t, turn.Battles, 1)
			battle := turn.Battles[0]
			require.Len(t, battle.Phases, tt.phases-1, "all but the first one, before anyone moves")
			assert.Equal(t, tt.rounds, battle.Phases[len(battle.Phases)-1].Round)

			states, seen := []game.TokenState{}, map[int]phase{}
			for _, token := range battle.Tokens {
				states = append(states, token.State)
			}
			dead := 0
			for i, p := range battle.Phases {
				for _, change := range p.Changes {
					states[change.Token] = change.TokenState
				}
				one := phase{number: i + 2, round: p.Round, actor: battle.Tokens[p.Token].Name, state: states[p.Token]}
				if p.Square != nil {
					one.square = *p.Square
				}
				if p.Attack != nil {
					one.target = battle.Tokens[p.Attack.Target].Name
					one.shields, one.armor, one.killed, one.deflected = p.Attack.Shields, p.Attack.Armor, p.Attack.Killed, p.Attack.Deflected
				}
				dead += one.killed
				seen[one.number] = one
			}
			for _, want := range tt.want {
				assert.Equal(t, want, seen[want.number])
			}
			assert.Equal(t, battle.Ours.Dead+battle.Theirs.Dead, dead)
		})
	}
}

// A battle with a starbase, too large for one block of the file.
func TestStarbaseInBattle(t *testing.T) {
	turn, err := legacy.Load(read(t, "battle-starbase", "game.xy"), read(t, "battle-starbase", "game.m6"), nil)
	require.NoError(t, err)
	bases := []game.Token{}
	for _, b := range turn.Battles {
		for _, token := range b.Tokens {
			assert.NotEmpty(t, token.Name)
			assert.Positive(t, token.State.Armor)
			if token.Starbase {
				bases = append(bases, token)
			}
		}
	}
	require.Len(t, bases, 1)
	assert.Equal(t, turn.Player, bases[0].Owner)
	assert.Zero(t, bases[0].Moves)
	assert.Nil(t, bases[0].Class)
}

// As phase 10 and phase 13 of the original.
func TestTokensOfBattle(t *testing.T) {
	turn, err := legacy.Load(read(t, "battle-shields", "game.xy"), read(t, "battle-shields", "game.m1"), nil)
	require.NoError(t, err)
	tokens := turn.Battles[0].Tokens
	require.Len(t, tokens, 4)
	scout, tanker := game.Scout, game.FuelTransport
	assert.Equal(t, game.Token{
		Owner: 1, Design: 4, Name: "Stalwart Defender", Hull: "Destroyer", Class: &scout, Square: game.Square{X: 8, Y: 5},
		Initiative: 4, Moves: 2, Primary: game.ArmedShips, Secondary: game.AnyPrey, Tactic: game.MaximizeDamageRatio,
		State: game.TokenState{Ships: 1, Armor: 219, Damaged: 1, Damage: 20},
	}, tokens[1])
	assert.Equal(t, game.Token{
		Design: 8, Name: "Super-Fuel Xport", Hull: "Super-Fuel Xport", Class: &tanker, Square: game.Square{X: 1, Y: 4},
		Moves: 5, Primary: game.NoPrey, Secondary: game.ArmedShips, Tactic: game.Disengage, ToLeave: 7,
		State: game.TokenState{Ships: 1, Armor: 12},
	}, tokens[2])
}
