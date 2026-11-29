class_name LevelNames
extends RefCounted
## The name of each level (the user's, 2026-11-28), shown on the level select. Index 0 is
## the intro; 1..8 are the numbered levels.

const NAMES: Array[String] = [
	"The Upper Echelon",
	"Tutorial",
	"Pride's Downfall",
	"Sin of Greed",
	"Abstract Transition",
	"Leaving Reality",
	"Tower of Babel",
	"God's Strength",
	"Stairway to the Higher Plain",
]
## Each level's art (the Chickbry scene), in the same order: shown behind the level select.
const ART: Array[String] = [
	"res://Assets/Levels/intro level.tscn",
	"res://Assets/Levels/level 1.tscn",
	"res://Assets/Levels/level 2.tscn",
	"res://Assets/Levels/level 3.tscn",
	"res://Assets/Levels/level 4.tscn",
	"res://Assets/Levels/level 5.tscn",
	"res://Assets/Levels/level 6.tscn",
	"res://Assets/Levels/level 7.tscn",
	"res://Assets/Levels/level 8.tscn",
]
## Whether each level is made yet, in the same order. The level select shows a lock on the
## rest and won't ride them (user, 2026-11-28: "add lock symbols for things not added").
## Levels 5..8 are still the bare template (art, spawn and portals, no course).
const ADDED: Array[bool] = [true, true, true, true, true, false, false, false, false]
const ROMAN: Array[String] = ["", "I", "II", "III", "IV", "V", "VI", "VII", "VIII"]
## The intro's place in [constant NAMES].
const INTRO := 0


## The name of [param level] (0 the intro), or empty past the list.
static func name_of(level: int) -> String:
	return NAMES[level] if level >= 0 and level < NAMES.size() else ""


## "Intro" or the level's number: where [param level] sits in the game.
static func place_of(level: int) -> String:
	return "Intro" if level == INTRO else str(level)


## "Prologue" for the intro, else "Trial" and the level in Roman numerals ("Trial III").
static func trial_of(level: int) -> String:
	if level == INTRO:
		return "Prologue"
	return "Trial %s" % (ROMAN[level] if level < ROMAN.size() else str(level))


## True if [param level] is made yet (see [constant ADDED]); false past the list.
static func is_added(level: int) -> bool:
	return level >= 0 and level < ADDED.size() and ADDED[level]
