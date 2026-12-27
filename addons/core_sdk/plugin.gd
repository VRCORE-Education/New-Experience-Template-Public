@tool
extends EditorPlugin
## Enabling the plugin registers the "Core" autoload.

func _enable_plugin() -> void:
	add_autoload_singleton("Core", "res://addons/core_sdk/core.gd")

func _disable_plugin() -> void:
	remove_autoload_singleton("Core")
