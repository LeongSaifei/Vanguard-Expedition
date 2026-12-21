extends SceneTree
## godot --headless --path . --script tools/convert_progression.gd -- SOURCE NEW_DIRECTORY [TEMPLATE=CLASS ...]
const Converter = preload("res://scripts/services/save_migrations/progression_copy.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var confirmations := {}
	if args.size() < 2:
		printerr("Expected SOURCE NEW_DIRECTORY [TEMPLATE=CLASS ...]")
		quit(2)
		return
	for i in range(2, args.size()):
		var parts := args[i].split("=")
		if parts.size() != 2 or confirmations.has(parts[0]):
			printerr("Invalid template confirmation")
			quit(2)
			return
		confirmations[parts[0]] = parts[1]
	var result := Converter.write_verified_copy(args[0], args[1], confirmations)
	print(JSON.stringify(result))
	quit(0 if result.ok else 1)
