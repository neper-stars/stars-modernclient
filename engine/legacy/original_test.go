package legacy

import (
	"os"
	"path/filepath"
	"testing"
)

// The environment before any terraforming is only in the file of a planet that was terraformed.
func TestOriginalEnvironment(t *testing.T) {
	files, err := filepath.Glob("../../testdata/*/*.m[0-9]*")
	if err != nil {
		t.Fatal(err)
	}
	changed := 0
	for _, file := range files {
		universe, err := os.ReadFile(filepath.Join(filepath.Dir(file), "game.xy")) //nolint:gosec // our test data
		if err != nil {
			continue
		}
		data, err := os.ReadFile(file) //nolint:gosec // our test data
		if err != nil {
			t.Fatal(err)
		}
		turn, err := Load(universe, data, nil)
		if err != nil {
			continue
		}
		for _, planet := range turn.Planets {
			if (planet.Original == nil) != (planet.Environment == nil) {
				t.Errorf("%s: %s has only one of the environments", file, planet.Name)
				continue
			}
			if planet.Original == nil || *planet.Original == *planet.Environment {
				continue
			}
			changed++
			for _, value := range []int{planet.Original.Gravity, planet.Original.Temperature, planet.Original.Radiation} {
				if value < 1 || value > 99 {
					t.Errorf("%s: %s was %+v", file, planet.Name, *planet.Original)
				}
			}
		}
	}
	t.Log(changed, "planets were terraformed")
	if changed == 0 {
		t.Error("no planet was terraformed")
	}
}
