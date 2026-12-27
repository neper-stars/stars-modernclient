package legacy

import "github.com/neper-stars/houston/data"

var (
	steadyEngines = map[int]bool{data.EngineTransGalacticMizerScoop: true, data.EngineGalaxyScoop: true}
	// safeEngines fly at warp 10 without danger.
	safeEngines = map[int]bool{
		data.EngineInterspace10: true, data.EngineEnigmaPulsar: true, data.EngineTransStar10: true,
		data.EngineTransGalacticMizerScoop: true, data.EngineGalaxyScoop: true,
	}
	tankers = map[int]bool{data.HullFuelTransport: true, data.HullSuperFuelXport: true}
)
