extends Control

signal stats_updated(data: Dictionary)

var name_label: Label
var class_label: Label
var level_label: Label
var xp_label: Label
var gathering_list: ItemList
var crafting_list: ItemList
var close_button: Button
var http_request: HTTPRequest

const SERVER_URL = "http://localhost:3000"  
const GATHERING_PROFESSIONS = ["herboriste", "paysan", "bûcheron", "mineur", "pêcheur", "chasseur"]
const CRAFTING_PROFESSIONS = ["cuisinier", "fabricant d'armure", "fabricant d'arme", "alchimiste"]

func _ready():
	name_label = $VBoxContainer/NameLabel
	class_label = $VBoxContainer/ClassLabel
	level_label = $VBoxContainer/LevelLabel
	xp_label = $VBoxContainer/XPLabel
	gathering_list = $VBoxContainer/GatheringList
	crafting_list = $VBoxContainer/CraftingList
	close_button = $VBoxContainer/CloseButton
	
	http_request = HTTPRequest.new()
	add_child(http_request)
	http_request.request_completed.connect(_on_request_completed)
	
	close_button.pressed.connect(_on_close_pressed)
	
	var character = Global.selected_character
	name_label.text = "Nom: " + character.get("name", "Inconnu")
	class_label.text = "Classe: " + character.get("class", "Inconnu")
	level_label.text = "Niveau: " + str(character.get("level", 1))
	xp_label.text = "XP: " + str(character.get("xp", 0))
	

	update_profession_lists()

func update_profession_lists():
	gathering_list.clear()
	crafting_list.clear()
	var character = Global.selected_character
	var gathering = character.get("gathering_professions", {})
	var crafting = character.get("crafting_professions", {})
	
	for profession in GATHERING_PROFESSIONS:
		var data = gathering.get(profession, { "level": 1, "xp": 0 })
		var level = data.get("level", 1)
		var xp = int(data.get("xp", 0))
		gathering_list.add_item("%s (Niveau %d, XP: %d/100)" % [profession, level, xp % 100])
	for profession in CRAFTING_PROFESSIONS:
		var data = crafting.get(profession, { "level": 1, "xp": 0 })
		var level = data.get("level", 1)
		var xp = int(data.get("xp", 0))
		crafting_list.add_item("%s (Niveau %d, XP: %d/100)" % [profession, level, xp % 100])

func _on_request_completed(result, response_code, headers, body):
	var json = JSON.new()
	if json.parse(body.get_string_from_utf8()) != OK:
		print("PersonnageStats: Erreur JSON")
		return
	var data = json.data
	
	if response_code == 200 && data.has("message") && data.message == "Métiers mis à jour":
		var character = Global.selected_character
		character.gathering_professions = data.gathering_professions
		character.crafting_professions = data.crafting_professions
		update_profession_lists()
		emit_signal("stats_updated", {"gathering_professions": character.gathering_professions, "crafting_professions": character.crafting_professions})
		print("PersonnageStats: Métiers mis à jour")
	else:
		print("PersonnageStats: Erreur =", data.error if data.get("error") else data)

func _on_close_pressed():
	queue_free()
