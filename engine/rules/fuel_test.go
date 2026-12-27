package rules_test

import (
	"testing"

	"github.com/stretchr/testify/assert"

	"github.com/neper-stars/stars-modernclient/engine/rules"
)

func TestFuel(t *testing.T) {
	engine := func(burns ...int) *rules.Engine {
		e := &rules.Engine{Count: 1, Needed: 1}
		copy(e.Burns[:], burns)
		return e
	}
	scoop := engine(0, 0, 0, 0, 0, 0, 0, 65, 90, 100, 130)
	thirsty := engine(0, 0, 25, 100, 100, 100, 180, 500, 800, 900, 1080)
	fleet := func(e *rules.Engine) rules.Fleet {
		return rules.Fleet{Fuel: 100, Ships: []rules.Ships{{Count: 1, Mass: 100, Engine: e}}}
	}

	assert.Equal(t, 5, fleet(thirsty).IdealWarp())
	assert.Equal(t, 6, fleet(scoop).IdealWarp(), "from 9, it slows down to burn nothing")
	_, infinite := fleet(scoop).Range()
	assert.True(t, infinite)
	distance, infinite := fleet(thirsty).Range()
	assert.False(t, infinite)
	assert.Equal(t, 200, distance)

	legs := []rules.Leg{{Distance: 25, Warp: 5, Refuels: true}, {Distance: 20, Warp: 5}, {Distance: 300}}
	assert.Equal(t, []int{13, 13, 13}, fleet(thirsty).FuelUse(legs), "the second flight starts with a full tank")

	loaded := fleet(thirsty)
	loaded.Cargo = 100
	loaded.Ships[0].Cargo = 100
	assert.Equal(t, 25, loaded.FuelUse(legs)[0])
	loaded.Thrifty = true
	assert.Equal(t, 22, loaded.FuelUse(legs)[0])

	incomplete := engine(0, 0, 0, 0, 0, 100)
	incomplete.Needed = 2
	assert.Greater(t, fleet(incomplete).FuelUse(legs)[0], 10000)
}
