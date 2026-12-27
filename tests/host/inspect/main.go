// Command inspect prints what a turn file says about its player: the research, that shows whether our
// orders were executed, and the punishments of the game.
package main

import (
	"encoding/json"
	"errors"
	"fmt"
	"os"

	"github.com/neper-stars/houston/blocks"
	"github.com/neper-stars/houston/parser"
)

type state struct {
	Percent  int  `json:"percent"`
	Field    int  `json:"field"`
	Cheater  bool `json:"cheater"`
	Crippled bool `json:"crippled"`
}

func main() {
	if err := run(); err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
}

func run() error {
	if len(os.Args) != 2 {
		return errors.New("usage: inspect TURN")
	}
	data, err := os.ReadFile(os.Args[1])
	if err != nil {
		return err
	}
	list, err := parser.FileData(data).BlockList()
	if err != nil {
		return err
	}
	player := -1
	for _, b := range list {
		switch o := b.(type) {
		case blocks.FileHeader:
			player = o.PlayerIndex()
		case blocks.PlayerBlock:
			if o.PlayerNumber == player {
				return json.NewEncoder(os.Stdout).Encode(state{
					Percent: o.ResearchPercentage, Field: o.CurrentResearchField,
					Cheater: o.Flags.Cheater, Crippled: o.Flags.Crippled,
				})
			}
		}
	}
	return errors.New("the player is not in the file")
}
