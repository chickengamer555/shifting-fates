class_name GameCredits
extends RefCounted
## The game's credits, as the GDD lists them, shared by the main menu's Credits screen and
## the roll at the end of the game ([CreditsRoll]).
##
## [constant SECTIONS] keeps the GDD's order (Programming, Composing, Level and environment
## modelling and design, Vfx, Sfx, Player and skateboard, Fonts, Everything else). Where the GDD
## says "credits for that", the names are filled in from [code]THIRD_PARTY.md[/code], which
## stays the place that lists every third-party file and its licence.

const TITLE := "Shifting Fates"
const AUTHOR := "Game by chickengamer555"
const ENGINE := "Built with Godot Engine"
## [heading, names...] in the GDD's order.
const SECTIONS: Array[Array] = [
	["Programming", "Chicken", "Godot Engine"],
	["Composing", "Chicken", "1b1t dragon"],
	["Level and environment modelling and design", "Chicken", "Chickbry 3D"],
	["Vfx", "Chicken", "Godot"],
	["Sfx", "Kenney (kenney.nl)", "Joseph Sardin, BigSoundBank", "wobbleboxx", "AntumDeluge",
		"qubodup", "rubberduck", "BMacZero", "Tsorthan Grove", "SketchMan3", "artisticdude",
		"Nocturnal_Vanguard (AuraVoice)", "via OpenGameArt.org"],
	["Player and skateboard", "Universal Animation Library by Quaternius",
		"Mini Skate by Kenney"],
	["Fonts", "Cinzel by The Cinzel Project Authors", "Inter by The Inter Project Authors",
		"Font Awesome Free", "The Jacatra by Ryal Docallisme HAS (combo score)",
		"KR Lynda's Christian Dings by KAT"],
	["Everything else", "Chicken"],
]
const THANKS := "Thank you for playing this demo."


## The credits as plain text: the title, then each heading over its names, a blank line
## between sections.
static func as_text() -> String:
	var parts: PackedStringArray = [TITLE, AUTHOR, ENGINE, ""]
	for section: Array in SECTIONS:
		parts.append(String(section[0]))
		for index: int in range(1, section.size()):
			parts.append(String(section[index]))
		parts.append("")
	parts.append(THANKS)
	return "\n".join(parts)
