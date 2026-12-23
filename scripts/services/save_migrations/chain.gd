extends RefCounted
## Sequential historical migrations, isolated from current-version validation.


const Format = preload("res://scripts/services/save_format.gd")
const Early = preload("res://scripts/services/save_migrations/v01_to_v06.gd")
const CalendarAndRoster = preload("res://scripts/services/save_migrations/v06_to_v11.gd")
const WorkshopAndShop = preload("res://scripts/services/save_migrations/v11_to_v15.gd")


static func upgrade(raw: Dictionary) -> Dictionary:
	var migrated := Early.apply(raw.duplicate(true))
	migrated = CalendarAndRoster.apply(migrated)
	migrated = WorkshopAndShop.apply(migrated)
	if int(migrated.version) == 15:
		migrated.version = 16
		migrated.camp_production = Format.CAMP_PRODUCTION_DEFAULT.duplicate()
	if int(migrated.version) == 16:
		migrated.version = 17
	if int(migrated.version) == 17:
		migrated.version = 18
	if int(migrated.version) == 18:
		migrated.version = 19
	# Keep version 19 until roster, formations and legacy books have been validated.
	if migrated.get("camp_hub") is Dictionary:
		var tasks: Variant = migrated.camp_hub.get("guide_tasks")
		if tasks is Dictionary:
			for field in ["done", "claimed"]:
				if tasks.get(field) is Array:
					tasks[field].erase("team_b")
			if tasks.get("learning") == "team_b":
				tasks.learning = ""
	return migrated
