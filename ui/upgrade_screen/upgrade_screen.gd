class_name UpgradeScreen
extends Control
## "Pick one of three" screen shown between floors.
##
## Pure view: it shows what it is given and reports the choice. It does not
## know about Game; ui/game_ui wires the two together.

## [param upgrade] is null when the player skips.
signal upgrade_chosen(upgrade: UpgradeData)
signal reroll_requested

const CARD_SCENE: PackedScene = preload("res://ui/upgrade_screen/upgrade_card.tscn")

@onready var _cards: HBoxContainer = %Cards
@onready var _reroll_button: Button = %RerollButton
@onready var _skip_button: Button = %SkipButton
@onready var _coins_label: Label = %CoinsLabel


func _ready() -> void:
	# The game pauses the tree while this is open.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_reroll_button.pressed.connect(func() -> void: reroll_requested.emit())
	_skip_button.pressed.connect(func() -> void: upgrade_chosen.emit(null))
	UiKit.wire_feedback(self)
	hide()


## Shows [param choices]. Also called again after a reroll.
func open(choices: Array[UpgradeData], reroll_cost: int) -> void:
	for card in _cards.get_children():
		# Removed at once (not just queued) so the new cards are the only children.
		_cards.remove_child(card)
		card.queue_free()
	for upgrade in choices:
		var card := CARD_SCENE.instantiate() as UpgradeCard
		_cards.add_child(card)
		card.setup(upgrade, RunState.inventory.get_count(upgrade.id))
		card.chosen.connect(func(chosen: UpgradeData) -> void: upgrade_chosen.emit(chosen))
	UiKit.wire_feedback(_cards)
	_coins_label.text = "Coins: %d" % RunState.coins
	_reroll_button.text = "Reroll (%d coins)" % reroll_cost
	_reroll_button.disabled = RunState.coins < reroll_cost
	show()
	if _cards.get_child_count() > 0:
		(_cards.get_child(0) as UpgradeCard).focus()


func close() -> void:
	hide()


func get_card_count() -> int:
	return _cards.get_child_count()
