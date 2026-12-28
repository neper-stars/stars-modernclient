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

// Shields that regenerate, against guns that hit all the tokens around. The game is made by tests/host/newgame, and the
// numbers are those of SetVCRBoard, GetVCRStats and DrawVCR of the original.
func TestRegeneratingShieldsAgainstGatlings(t *testing.T) {
	const small, large, single = 1, 4, 5 // tokens with 2, 3 and 1 ships
	type states map[int]game.TokenState
	turn, err := legacy.Load(read(t, "battle-regeneration", "game.xy"), read(t, "battle-regeneration", "game.m1"), nil)
	require.NoError(t, err)
	require.Len(t, turn.Battles, 1)
	battle := turn.Battles[0]
	require.Len(t, battle.Phases, 37)

	now := states{}
	for _, i := range []int{small, large, single} {
		now[i] = battle.Tokens[i].State
	}
	assert.Equal(t, states{
		small: {Ships: 2, Armor: 90, Shields: 224}, large: {Ships: 3, Armor: 135, Shields: 336}, single: {Ships: 1, Armor: 45, Shields: 112},
	}, now)

	want := map[int]states{ // after each phase
		20: {small: {Ships: 2, Armor: 90, Shields: 146}, large: {Ships: 3, Armor: 135, Shields: 258}, single: {Ships: 1, Armor: 45, Shields: 34}},
		21: {small: {Ships: 2, Armor: 90, Shields: 68}, large: {Ships: 3, Armor: 135, Shields: 186}, single: {Ships: 1, Armor: 1, Damaged: 1, Damage: 97}},
		// The next round: a tenth of the shields is back, but not for those that have none left
		22: {small: {Ships: 2, Armor: 90, Shields: 90}, large: {Ships: 3, Armor: 135, Shields: 225}, single: {Ships: 1, Armor: 1, Damaged: 1, Damage: 97}},
		27: {small: {Ships: 2, Armor: 90, Shields: 12}, large: {Ships: 3, Armor: 135, Shields: 147}, single: {}},
		28: {small: {Ships: 1, Armor: 24, Damaged: 1, Damage: 46}, large: {Ships: 3, Armor: 135, Shields: 75}, single: {}},
		33: {small: {}, large: {Ships: 3, Armor: 132, Shields: 38, Damaged: 3, Damage: 2}, single: {}},
		37: {small: {}, large: {}, single: {}},
	}
	attacks := map[int]game.Attack{
		20: {Target: small, Shields: 234}, 21: {Target: small, Shields: 190, Armor: 44}, 27: {Target: small, Shields: 156, Armor: 1, Killed: 1},
		28: {Target: small, Shields: 90, Armor: 66, Killed: 1}, 33: {Target: small, Shields: 76, Armor: 27, Killed: 1},
	}
	for i, p := range battle.Phases {
		for _, c := range p.Changes {
			if _, followed := now[c.Token]; followed {
				now[c.Token] = c.TokenState
			}
		}
		if expected, found := want[i+1]; found {
			assert.Equal(t, expected, now, "phase %d", i+1)
		}
		if expected, found := attacks[i+1]; found {
			require.NotNil(t, p.Attack)
			hit := map[int]bool{}
			for _, shot := range p.Attack.Shots {
				assert.Equal(t, game.Beam, shot.Weapon)
				hit[shot.Token] = true
			}
			assert.Greater(t, len(hit), 1, "several tokens at once")
			got := *p.Attack
			got.Shots = nil
			assert.Equal(t, expected, got, "phase %d", i+1)
		}
	}

	// The original shows less shields to the other player, whose file does not say that they regenerate
	other, err := legacy.Load(read(t, "battle-regeneration", "game.xy"), read(t, "battle-regeneration", "game.m2"), nil)
	require.NoError(t, err)
	require.Len(t, other.Battles, 1)
	assert.Equal(t, battle.Tokens, other.Battles[0].Tokens)
	assert.Equal(t, battle.Phases, other.Battles[0].Phases)
}
