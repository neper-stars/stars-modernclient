package legacy_test

import (
	"os"
	"path/filepath"
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"github.com/neper-stars/stars-modernclient/engine/legacy"
)

func TestRaceTemplatesAreKeptByTheirFile(t *testing.T) {
	for _, name := range []string{"humanoid", "rabbitoid", "insectoid", "nucleotid", "silicanoid", "antetheral"} {
		t.Run(name, func(t *testing.T) {
			config, err := legacy.RaceTemplate(name)
			require.NoError(t, err)
			check := legacy.CheckRace(config)
			assert.True(t, check.IsValid, check.Errors)
			assert.GreaterOrEqual(t, check.Points, 0)
			file, err := legacy.MakeRace(config)
			require.NoError(t, err)
			read, err := legacy.ReadRace(file)
			require.NoError(t, err)
			again := legacy.CheckRace(read)
			assert.Equal(t, check.Points, again.Points)
			// What an immune race would prefer has no meaning, and is not in the file
			for _, race := range []*legacy.RaceConfig{&config, &read} {
				if race.GravityImmune {
					race.GravityCenter, race.GravityWidth = 0, 0
				}
				if race.TemperatureImmune {
					race.TemperatureCenter, race.TemperatureWidth = 0, 0
				}
				if race.RadiationImmune {
					race.RadiationCenter, race.RadiationWidth = 0, 0
				}
			}
			assert.Equal(t, config, read)
		})
	}
	_, err := legacy.RaceTemplate("hobbit")
	require.ErrorContains(t, err, "unknown template: hobbit")
}

func TestCheckRace(t *testing.T) {
	config, err := legacy.RaceTemplate("humanoid")
	require.NoError(t, err)
	check := legacy.CheckRace(config)
	assert.Equal(t, 25, check.Points, "as in the original")
	assert.Len(t, check.PRTInfos, 10)
	assert.Len(t, check.LRTInfos, 14)
	assert.Equal(t, "15mR to 85mR", check.Habitability.RadiationRange)
	assert.NotNil(t, check.Errors)
	assert.NotNil(t, check.Warnings)

	config.RadiationImmune = true
	config.GrowthRate = 20
	check = legacy.CheckRace(config)
	assert.Equal(t, "Immune", check.Habitability.RadiationRange)
	assert.False(t, check.IsValid)
	assert.Less(t, check.Points, 0)
	_, err = legacy.MakeRace(config)
	require.ErrorIs(t, err, legacy.ErrNegativePoints)

	config.SingularName = ""
	_, err = legacy.MakeRace(config)
	require.EqualError(t, err, "validation failed: singular name is required", "as in astrum")
}

func TestDamagedRace(t *testing.T) {
	config, err := legacy.RaceTemplate("humanoid")
	require.NoError(t, err)
	config.GravityWidth = 0
	check := legacy.CheckRace(config)
	assert.False(t, check.IsValid)
	assert.NotEmpty(t, check.Errors)
}

func TestLastRaceIcon(t *testing.T) {
	config, err := legacy.RaceTemplate("humanoid")
	require.NoError(t, err)
	config.Icon = 32
	file, err := legacy.MakeRace(config)
	require.NoError(t, err)
	read, err := legacy.ReadRace(file)
	require.NoError(t, err)
	assert.Equal(t, 32, read.Icon, "0 in the file, that has no picture in the builder")
}

func TestReadRaceOfTheOriginal(t *testing.T) {
	files, err := filepath.Glob("../../../houston/testdata/scenario-racefiles/*.r[0-9]")
	require.NoError(t, err)
	if len(files) == 0 {
		t.Skip("needs the sources of houston next to this repository")
	}
	for _, name := range files {
		file, err := os.ReadFile(name)
		require.NoError(t, err)
		config, err := legacy.ReadRace(file)
		require.NoError(t, err, name)
		assert.NotEmpty(t, config.SingularName, name)
	}
	_, err = legacy.ReadRace([]byte("not a race"))
	require.ErrorIs(t, err, legacy.ErrInvalidFile)
}
