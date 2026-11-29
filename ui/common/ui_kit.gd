class_name UiKit
extends RefCounted
## Small helpers shared by every UI screen.

const _WIRED_META: StringName = &"ui_kit_wired"


## Makes every button under [param root] emit EventBus.ui_feedback for hover
## and click, so screens get sound without each one wiring it by hand.
## Safe to call again after adding buttons at runtime.
static func wire_feedback(root: Node) -> void:
	var buttons := root.find_children("*", "BaseButton", true, false)
	if root is BaseButton:
		buttons.append(root)
	for node in buttons:
		var button := node as BaseButton
		if button.has_meta(_WIRED_META):
			continue
		button.set_meta(_WIRED_META, true)
		button.pressed.connect(func() -> void: EventBus.ui_feedback.emit(&"click"))
		button.mouse_entered.connect(func() -> void:
			if not button.disabled:
				EventBus.ui_feedback.emit(&"hover"))
		button.focus_entered.connect(func() -> void: EventBus.ui_feedback.emit(&"hover"))
