package legacy

import (
	"github.com/neper-stars/houston/data"

	"github.com/neper-stars/stars-modernclient/engine/game"
)

// The words of the original, in the order of their numbers in the files.
var (
	universeSizes   = []string{"Tiny", "Small", "Medium", "Large", "Huge"}
	densities       = []string{"Sparse", "Normal", "Dense", "Packed"}
	playerPositions = []string{"Close", "Moderate", "Farther", "Distant"}
)

func (r reader) parameters() game.Parameters {
	name := func(names []string, number uint16) string {
		if int(number) < len(names) {
			return names[number]
		}
		return ""
	}
	has := r.store.HasGameSetting
	return game.Parameters{
		UniverseSize: name(universeSizes, r.store.UniverseSize), Density: name(densities, r.store.Density),
		PlayerPositions: name(playerPositions, r.store.StartingDistance),
		MaximumMinerals: has(data.GameSettingMaxMinerals), SlowerTech: has(data.GameSettingSlowTech),
		AcceleratedPlay: has(data.GameSettingAcceleratedBBS), NoRandomEvents: has(data.GameSettingNoRandomEvents),
		ComputersAllied: has(data.GameSettingComputerAlliances), PublicScores: has(data.GameSettingPublicScores),
		GalaxyClumping: has(data.GameSettingGalaxyClumping),
	}
}
