package rules_test

import (
	"testing"

	"github.com/stretchr/testify/assert"

	"github.com/neper-stars/stars-modernclient/engine/rules"
)

func TestHabitableOdds(t *testing.T) {
	all := &rules.Band{Low: 0, High: 100}
	assert.Equal(t, 0, rules.HabitableOdds(nil, nil, nil))
	assert.Equal(t, 0, rules.HabitableOdds(all, nil, all))
	assert.Equal(t, 1, rules.HabitableOdds(nil, all, &rules.Band{Low: 1, High: 100}), "virtually all")
	middle := &rules.Band{Low: 15, High: 85}
	assert.Equal(t, 2, rules.HabitableOdds(middle, middle, middle), "of the Humanoid, as the original")
}
