package rules

// Price of a field of research for a race.
type Price int

// The prices.
const (
	Expensive Price = iota // 75% more
	Normal
	Cheap // half
)

// levelCosts are before what the other levels add. The first one is level 1.
var levelCosts = []int{
	50, 80, 130, 210, 340, 550, 890, 1440, 2330, 3770, 6100, 9870, 13850,
	18040, 22440, 27050, 31870, 36900, 42140, 47590, 53250, 59120, 65200, 71490, 77990, 84700,
}

// NextLevel is the cost of the level after this one, false when it is the last. `all` is the sum of the levels in all
// the fields. (GetTechLevelCost in research.c of the original.)
func NextLevel(level, all int, price Price, slow bool) (cost int, ok bool) {
	if level >= len(levelCosts) {
		return 0, false
	}
	cost = levelCosts[level] + 10*all
	switch price {
	case Expensive:
		cost += cost - cost/4
	case Cheap:
		cost /= 2
	}
	if slow {
		cost *= 2
	}
	return cost, true
}

// ResearchYears is how long it takes to spend this, false for ever. With generalized research, only a half goes to the
// field that the player chose.
func ResearchYears(needed, budget int, generalized bool) (years int, ok bool) {
	if needed == 0 {
		return 1, true
	}
	if budget == 0 {
		return 0, false
	}
	if generalized {
		budget -= budget / 2
	}
	return (needed + budget - 1) / budget, true
}
