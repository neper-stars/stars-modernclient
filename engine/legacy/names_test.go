package legacy

import (
	"testing"

	"github.com/stretchr/testify/assert"
)

func TestPlural(t *testing.T) {
	for _, one := range [][3]string{
		{"Halfling", "Halflings", "Halflings"}, {"Human", "", "Humans"}, {"Atlantis ", " ", "Atlantis"}, {"Chinese", "", "Chinese"}, {"", "", ""},
	} {
		assert.Equal(t, one[2], plural(one[0], one[1]))
	}
}
