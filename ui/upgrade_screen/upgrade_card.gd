class_name UpgradeCard
extends PanelContainer
## One selectable upgrade on the choice screen. Everything shown is derived
## from the [UpgradeData], so new upgrades need no UI work.

signal chosen(upgrade: UpgradeData)

var upgrade: UpgradeData

@onready var _accent: ColorRect = %Accent
@onready var _rarity_label: Label = %RarityLabel
@onready var _name_label: Label = %NameLabel
@onready var _stats_label: Label = %StatsLabel
@onready var _description_label: Label = %DescriptionLabel
@onready var _owned_label: Label = %OwnedLabel
@onready var _take_button: Button = %TakeButton


func _ready() -> void:
	_take_button.pressed.connect(func() -> void: chosen.emit(upgrade))


## Fills the card. [param owned] is how many the player already holds.
## Call after the card is in the tree.
func setup(p_upgrade: UpgradeData, owned: int) -> void:
	upgrade = p_upgrade
	_accent.color = upgrade.color
	_rarity_label.text = UpgradeData.RARITY_NAMES.get(upgrade.rarity, "")
	_rarity_label.modulate = upgrade.color.lightened(0.3)
	_name_label.text = upgrade.display_name
	_stats_label.text = "\n".join(upgrade.describe_modifiers())
	_description_label.text = upgrade.description
	_owned_label.text = "Owned: %d / %d" % [owned, upgrade.max_stacks] if upgrade.max_stacks > 0 else "Owned: %d" % owned


func focus() -> void:
	_take_button.grab_focus()
