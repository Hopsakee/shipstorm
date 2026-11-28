extends RefCounted
## The storm: game rules (not physics) for how the trouble grows over time.
## The storm goes up one level at fixed steps, so players can see it coming.
## Each level means higher waves and leaks that come faster.

const Tuning = preload("res://scripts/tuning.gd")


## Storm level after a number of seconds: 1 at the start, up to the maximum.
static func level_at(seconds: float) -> int:
	return clampi(1 + int(seconds / Tuning.STORM_STEP_SECONDS), 1, Tuning.STORM_MAX_LEVEL)


## Wave amplitude (half the height from trough to crest, in metres) at a storm level.
static func wave_amplitude(level: int) -> float:
	return Tuning.WAVE_AMPLITUDE_START + Tuning.WAVE_AMPLITUDE_PER_LEVEL * (level - 1)


## Seconds between new leaks at a storm level: twice as often at level 2, and so on.
## A smaller crew gets fewer leaks, so that every sailor has about as many
## leaks to deal with as in a full boat: half as many for two sailors as for four.
static func leak_interval(level: int, crew: int = Tuning.SAILOR_COUNT) -> float:
	var full_boat: float = Tuning.LEAK_INTERVAL_START / level
	if not Tuning.SMALL_CREW_FEWER_LEAKS:
		return full_boat
	return full_boat * Tuning.SAILOR_COUNT / clampi(crew, 1, Tuning.SAILOR_COUNT)


## Wind speed in metres per second at a storm level.
static func wind_speed(level: int) -> float:
	return Tuning.WIND_SPEED_START + Tuning.WIND_SPEED_PER_LEVEL * (level - 1)


## How far the storm has built up, from 0 (level 1) to 1 (highest level). For looks and sound.
static func strength(level: int) -> float:
	return float(level - 1) / float(Tuning.STORM_MAX_LEVEL - 1)
