package legacy

import (
	"errors"
	"fmt"
	"slices"

	"github.com/neper-stars/houston"
	"github.com/neper-stars/houston/blocks"
	"github.com/neper-stars/houston/data"
	"github.com/neper-stars/houston/race"
	"github.com/neper-stars/houston/store"
)

// This is what app_race_builder.go of astrum does, with the same JSON: the race builder of the lobby is the one of astrum.

// The reasons why a race cannot be made
var (
	ErrInvalidRace    = errors.New("validation failed")
	ErrNegativePoints = errors.New("race has negative advantage points")
)

// raceIcons are numbered from 1 in the builder. The file has 0 for the last one.
const raceIcons = 32

// RaceConfig is what the player chooses in the race builder
type RaceConfig struct {
	SingularName string `json:"singularName"`
	PluralName   string `json:"pluralName"`
	Password     string `json:"password"`
	Icon         int    `json:"icon"`

	PRT int   `json:"prt"`
	LRT []int `json:"lrt"`

	GravityCenter     int  `json:"gravityCenter"`
	GravityWidth      int  `json:"gravityWidth"`
	GravityImmune     bool `json:"gravityImmune"`
	TemperatureCenter int  `json:"temperatureCenter"`
	TemperatureWidth  int  `json:"temperatureWidth"`
	TemperatureImmune bool `json:"temperatureImmune"`
	RadiationCenter   int  `json:"radiationCenter"`
	RadiationWidth    int  `json:"radiationWidth"`
	RadiationImmune   bool `json:"radiationImmune"`

	GrowthRate int `json:"growthRate"`

	ColonistsPerResource int  `json:"colonistsPerResource"`
	FactoryOutput        int  `json:"factoryOutput"`
	FactoryCost          int  `json:"factoryCost"`
	FactoryCount         int  `json:"factoryCount"`
	FactoriesUseLessGerm bool `json:"factoriesUseLessGerm"`
	MineOutput           int  `json:"mineOutput"`
	MineCost             int  `json:"mineCost"`
	MineCount            int  `json:"mineCount"`

	ResearchEnergy       int  `json:"researchEnergy"`
	ResearchWeapons      int  `json:"researchWeapons"`
	ResearchPropulsion   int  `json:"researchPropulsion"`
	ResearchConstruction int  `json:"researchConstruction"`
	ResearchElectronics  int  `json:"researchElectronics"`
	ResearchBiotech      int  `json:"researchBiotech"`
	TechsStartHigh       bool `json:"techsStartHigh"`

	LeftoverPointsOn int `json:"leftoverPointsOn"`
}

// RaceCheck is what the builder shows of the choices
type RaceCheck struct {
	Points       int            `json:"points"`
	IsValid      bool           `json:"isValid"`
	Errors       []RaceProblem  `json:"errors"`
	Warnings     []string       `json:"warnings"`
	Habitability RaceTolerances `json:"habitability"`
	PRTInfos     []RaceTrait    `json:"prtInfos"`
	LRTInfos     []RaceTrait    `json:"lrtInfos"`
}

// RaceProblem is a choice that is not possible
type RaceProblem struct {
	Field   string `json:"field"`
	Message string `json:"message"`
}

// RaceTrait describes a primary or a lesser trait
type RaceTrait struct {
	Index     int    `json:"index"`
	Code      string `json:"code"`
	Name      string `json:"name"`
	Desc      string `json:"desc"`
	PointCost int    `json:"pointCost"`
}

// RaceTolerances are the environments in which the race can live, as the player reads them
type RaceTolerances struct {
	GravityMin        string `json:"gravityMin"`
	GravityMax        string `json:"gravityMax"`
	GravityRange      string `json:"gravityRange"`
	GravityImmune     bool   `json:"gravityImmune"`
	TemperatureMin    string `json:"temperatureMin"`
	TemperatureMax    string `json:"temperatureMax"`
	TemperatureRange  string `json:"temperatureRange"`
	TemperatureImmune bool   `json:"temperatureImmune"`
	RadiationMin      string `json:"radiationMin"`
	RadiationMax      string `json:"radiationMax"`
	RadiationRange    string `json:"radiationRange"`
	RadiationImmune   bool   `json:"radiationImmune"`
}

// CheckRace gives the advantage points and the problems of a race
func CheckRace(config RaceConfig) RaceCheck {
	state := builderOf(config).Get()
	check := RaceCheck{
		Points:       state.Points,
		IsValid:      state.IsValid,
		Errors:       []RaceProblem{},
		Warnings:     append([]string{}, state.Warnings...),
		Habitability: tolerances(config),
	}
	for _, problem := range state.Errors {
		check.Errors = append(check.Errors, RaceProblem{Field: problem.Field, Message: problem.Message})
	}
	for _, trait := range data.AllPRTs {
		check.PRTInfos = append(check.PRTInfos, RaceTrait{trait.Index, trait.Code, trait.Name, trait.Desc, trait.PointCost})
	}
	for _, trait := range data.AllLRTs {
		check.LRTInfos = append(check.LRTInfos, RaceTrait{trait.Index, trait.Code, trait.Name, trait.Desc, trait.PointCost})
	}
	return check
}

// RaceTemplate gives one of the predefined races of the original
func RaceTemplate(name string) (RaceConfig, error) {
	templates := map[string]func() *race.Race{
		"humanoid":   race.Humanoid,
		"rabbitoid":  race.Rabbitoid,
		"insectoid":  race.Insectoid,
		"nucleotid":  race.Nucleotid,
		"silicanoid": race.Silicanoid,
		"antetheral": race.Antetheral,
		"random":     race.Random,
	}
	template, ok := templates[name]
	if !ok {
		return RaceConfig{}, fmt.Errorf("unknown template: %s", name)
	}
	return configOf(template()), nil
}

// ReadRace gives the choices with which a race file was made, except the password: only its hash is there
func ReadRace(file []byte) (RaceConfig, error) {
	list, err := houston.FileData(file).BlockList()
	if err != nil {
		return RaceConfig{}, fmt.Errorf("%w: %w", ErrInvalidFile, err)
	}
	for _, block := range list {
		if player, ok := block.(blocks.PlayerBlock); ok && player.Valid {
			return configOf(store.PlayerBlockToRace(&player)), nil
		}
	}
	return RaceConfig{}, fmt.Errorf("%w: no valid player block found in race file", ErrInvalidFile)
}

// MakeRace gives a race file
func MakeRace(config RaceConfig) ([]byte, error) {
	builder := builderOf(config)
	switch state := builder.Get(); {
	case len(state.Errors) > 0:
		return nil, fmt.Errorf("%w: %s", ErrInvalidRace, state.Errors[0].Message)
	case state.Points < 0:
		return nil, ErrNegativePoints
	}
	made, err := builder.Finish()
	if err != nil {
		return nil, fmt.Errorf("%w: %w", ErrInvalidRace, err)
	}
	return store.CreateRaceFile(made, 1)
}

func builderOf(config RaceConfig) *race.Builder {
	builder := race.New()
	builder.Name(config.SingularName, config.PluralName)
	builder.Password(config.Password)
	builder.Icon(config.Icon % raceIcons)

	builder.PRT(config.PRT)
	var traits []int
	for _, trait := range data.AllLRTs {
		if slices.Contains(config.LRT, trait.Index) {
			traits = append(traits, trait.Index)
		}
	}
	builder.SetLRTs(race.LRTs(traits...))

	builder.GravityImmune(config.GravityImmune)
	builder.Gravity(config.GravityCenter, config.GravityWidth)
	builder.TemperatureImmune(config.TemperatureImmune)
	builder.Temperature(config.TemperatureCenter, config.TemperatureWidth)
	builder.RadiationImmune(config.RadiationImmune)
	builder.Radiation(config.RadiationCenter, config.RadiationWidth)
	builder.GrowthRate(config.GrowthRate)

	builder.ColonistsPerResource(config.ColonistsPerResource)
	builder.Factories(config.FactoryOutput, config.FactoryCost, config.FactoryCount, config.FactoriesUseLessGerm)
	builder.Mines(config.MineOutput, config.MineCost, config.MineCount)

	builder.Research(config.ResearchEnergy, config.ResearchWeapons, config.ResearchPropulsion,
		config.ResearchConstruction, config.ResearchElectronics, config.ResearchBiotech)
	builder.TechsStartHigh(config.TechsStartHigh)
	builder.LeftoverPointsOn(race.LeftoverPointsOption(config.LeftoverPointsOn))
	return builder
}

func configOf(r *race.Race) RaceConfig {
	traits := []int{}
	for _, trait := range data.AllLRTs {
		if r.LRT&race.LRTs(trait.Index) != 0 {
			traits = append(traits, trait.Index)
		}
	}
	icon := r.Icon
	if icon == 0 {
		icon = raceIcons
	}
	return RaceConfig{
		SingularName: r.SingularName, PluralName: r.PluralName, Password: r.Password, Icon: icon,
		PRT: r.PRT, LRT: traits,
		GravityCenter: r.GravityCenter, GravityWidth: r.GravityWidth, GravityImmune: r.GravityImmune,
		TemperatureCenter: r.TemperatureCenter, TemperatureWidth: r.TemperatureWidth, TemperatureImmune: r.TemperatureImmune,
		RadiationCenter: r.RadiationCenter, RadiationWidth: r.RadiationWidth, RadiationImmune: r.RadiationImmune,
		GrowthRate:           r.GrowthRate,
		ColonistsPerResource: r.ColonistsPerResource,
		FactoryOutput:        r.FactoryOutput, FactoryCost: r.FactoryCost, FactoryCount: r.FactoryCount,
		FactoriesUseLessGerm: r.FactoriesUseLessGerm,
		MineOutput:           r.MineOutput, MineCost: r.MineCost, MineCount: r.MineCount,
		ResearchEnergy: r.ResearchEnergy, ResearchWeapons: r.ResearchWeapons, ResearchPropulsion: r.ResearchPropulsion,
		ResearchConstruction: r.ResearchConstruction, ResearchElectronics: r.ResearchElectronics, ResearchBiotech: r.ResearchBiotech,
		TechsStartHigh:   r.TechsStartHigh,
		LeftoverPointsOn: int(r.LeftoverPointsOn),
	}
}

func tolerances(config RaceConfig) RaceTolerances {
	const highest = 100 // of the scale of each environment
	ends := func(center, width int) (low, high int) {
		return min(max(center-width, 0), highest), min(max(center+width, 0), highest)
	}
	display := func(center, width int, immune bool, text func(int) string) (least, most, all string) {
		low, high := ends(center, width)
		all = text(low) + " to " + text(high)
		if immune {
			all = "Immune"
		}
		return text(low), text(high), all
	}

	result := RaceTolerances{
		GravityImmune:     config.GravityImmune,
		TemperatureImmune: config.TemperatureImmune,
		RadiationImmune:   config.RadiationImmune,
	}
	result.GravityMin, result.GravityMax, result.GravityRange = display(
		config.GravityCenter, config.GravityWidth, config.GravityImmune, blocks.GravityDisplayString)
	result.TemperatureMin, result.TemperatureMax, result.TemperatureRange = display(
		config.TemperatureCenter, config.TemperatureWidth, config.TemperatureImmune, blocks.TemperatureDisplayString)
	result.RadiationMin, result.RadiationMax, result.RadiationRange = display(
		config.RadiationCenter, config.RadiationWidth, config.RadiationImmune, blocks.RadiationDisplayString)
	return result
}
