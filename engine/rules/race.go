package rules

// Band is where a race can live, from 0 to 100.
type Band struct {
	Low, High int
}

// HabitableOdds tells how rare the planets are where a race can live: one of so many. It is 0 when it can live on all of
// them. A race is immune to what is nil. As the original, it rounds after each condition.
func HabitableOdds(gravity, temperature, radiation *Band) int {
	const whole, total = 100, 1_000_000 // of one condition, and of the three
	share := 1
	for _, band := range []*Band{gravity, temperature} {
		if band == nil || band.High-band.Low == whole {
			share *= whole
			continue
		}
		// The extremes are rarer, the closer they are to the ends
		found := 0
		for v := band.Low; v <= band.High; v++ {
			found += min(v, 10, whole-v)
		}
		share = share * found / 9
	}
	if radiation == nil {
		share *= whole
	} else {
		share *= radiation.High - radiation.Low
	}
	if share == total {
		return 0
	}
	share = max(1, share)
	return (share/2 + total) / share
}
