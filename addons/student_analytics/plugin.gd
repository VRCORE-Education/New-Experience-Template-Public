@tool
extends EditorPlugin
## Switched on in Project Settings, Plugins: adds the StudentData autoload.

func _enable_plugin() -> void:
	add_autoload_singleton("StudentData", "res://addons/student_analytics/student_data.gd")

func _disable_plugin() -> void:
	remove_autoload_singleton("StudentData")
