// Package game describes the game as a player sees it, and the orders they give.
//
// It knows nothing of the files of the original game, nor of its limits: files
// are the business of package legacy, that will disappear with them. The JSON of
// these types is what the interface, and later neper and MCP, exchange.
package game

// Schema is the version of the JSON. Change it with the decoders in Elm.
const Schema = 1

// Turn is what a player knows this year. It only holds what the game shows to a
// human.
type Turn struct {
	Schema  int      `json:"schema"`
	Game    string   `json:"game"`
	Year    int      `json:"year"`
	Player  int      `json:"player"` // from 0
	Planets []Planet `json:"planets"`
	Fleets  []Fleet  `json:"fleets"`
}

// Planet is a planet of the map.
type Planet struct {
	ID    int    `json:"id"` // from 0, displayed as ID+1
	Name  string `json:"name"`
	X     int    `json:"x"`
	Y     int    `json:"y"`
	Owner *int   `json:"owner"` // nil without colonists, or when they were never seen
}

// Fleet is a fleet of the player, or one the player sees.
type Fleet struct {
	Owner  int `json:"owner"`
	Number int `json:"number"` // from 0, displayed as Number+1
	X      int `json:"x"`
	Y      int `json:"y"`
	Ships  int `json:"ships"`
}
