extends Overlay
## One tutorial coach mark: a short line and OK.

@onready var _text: RichTextLabel = %Text
@onready var _ok: Button = %Ok


func setup(text: String, ok: String) -> void:
	_text.text = "[center]" + InfoText.stat_markup(text) + "[/center]"
	_ok.text = ok


func _ready() -> void:
	_ok.pressed.connect(func() -> void:
		Audio.play("click")
		close(true))
