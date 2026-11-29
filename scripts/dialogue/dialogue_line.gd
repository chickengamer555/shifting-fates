class_name DialogueLine
extends Resource
## One line of dialogue: who says it, what they say, and an optional story event.

## A speaker id from [DialogueSpeakers], e.g. [code]&"god"[/code].
@export var speaker: StringName = DialogueSpeakers.NARRATION
## The words, revealed by the typewriter. A [code]{action}[/code] token (e.g.
## [code]{jump}[/code], [code]{move}[/code]) names that control on the device in use, see
## [method shown_text].
@export_multiline var text: String = ""
## Forces a box style ([code]god[/code], [code]player[/code], [code]neutral[/code]).
## Empty picks the style from the speaker.
@export var style: StringName = &""
## Fired through [signal DialogueRunner.event_triggered] when this line starts, e.g.
## [code]&"open_player_paint"[/code]. Empty for none.
@export var event: StringName = &""
## Words from this index on (counting from 0) are drawn wrecked for the whole line, so they
## cannot be read (e.g. what a god lets slip). Negative: none.
@export var glitch_from_word: int = -1
## Another speaker id the line is torn between: while it is on screen the words keep jumping
## between [member speaker]'s look and this one's, as if both said it (see
## [member DialogueBox.torn]). Empty: an ordinary line.
@export var torn_with: StringName = &""
## Tutorial course step this line teaches (a [CourseProgress] step id, e.g. [code]&"grind"[/code]).
## Such a line is not read out in the dialogue box: the [TutorialCourse] shows it on the fly,
## at the moment the player needs it. Empty: an ordinary line.
@export var course_step: StringName = &""
## Author's note, never shown in game (e.g. "placeholder: rewrite once grinding is final").
@export_multiline var note: String = ""


## [member text] with its control tokens named for the keyboard or the controller, whichever
## the player used last ([method InputBindings.fill]).
func shown_text() -> String:
	return InputBindings.fill(text)
