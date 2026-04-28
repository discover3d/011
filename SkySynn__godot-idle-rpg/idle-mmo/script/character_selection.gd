extends Control

var character_list: ItemList
var create_button: Button
var play_button: Button
var message_label: Label
var http_request: HTTPRequest

const SERVER_URL = "http://localhost:3000"

func _ready():
	character_list = $VBoxContainer/CharacterList
	create_button = $VBoxContainer/CreateButton
	play_button = $VBoxContainer/PlayButton
	message_label = $VBoxContainer/MessageLabel
	
	http_request = HTTPRequest.new()
	add_child(http_request)
	http_request.request_completed.connect(_on_request_completed)
	
	create_button.pressed.connect(_on_create_pressed)
	play_button.pressed.connect(_on_play_pressed)
	
	_load_characters()

func _load_characters():
	character_list.clear()
	var email = Global.player_data.email
	if not email:
		message_label.text = "Erreur: Aucun utilisateur connecté"
		return
	var error = http_request.request(
		SERVER_URL + "/characters/" + email,
		[],
		HTTPClient.METHOD_GET
	)
	if error != OK:
		message_label.text = "Erreur requête: " + str(error)
		return
	message_label.text = "Chargement personnages..."

func _on_create_pressed():
	get_tree().change_scene_to_file("res://scene/menu principal/CharacterCreation.tscn")

func _on_play_pressed():
	var selected = character_list.get_selected_items()
	if selected.size() == 0:
		message_label.text = "Sélectionnez un personnage"
		return
	
	var character = character_list.get_item_metadata(selected[0])
	Global.selected_character = character
	message_label.text = "Lancement jeu avec " + str(character.name)
	get_tree().change_scene_to_file("res://scene/menu jeu/Game_base.tscn")

func _on_request_completed(result, response_code, headers, body):
	var json = JSON.new()
	var parse_result = json.parse(body.get_string_from_utf8())
	if parse_result != OK:
		message_label.text = "Erreur JSON: " + json.get_error_message()
		return
	
	var data = json.data
	if typeof(data) == TYPE_DICTIONARY and data.has("error"):
		message_label.text = "Erreur: " + str(data.error)
		return
	
	if response_code == 200:  # Liste personnages
		if typeof(data) == TYPE_ARRAY and data.size() == 0:
			character_list.add_item("Aucun personnage actuellement")
			character_list.set_item_selectable(0, false)
		elif typeof(data) == TYPE_ARRAY:
			for character in data:
				var name = str(character.name) if character.has("name") and character.name else "Inconnu"
				var class_Name = str(character.class) if character.has("class") and character.class else "Aucune"
				var level = int(character.level) if character.has("level") and character.level != null else 1
				var xp = int(character.xp) if character.has("xp") and character.xp != null else 0
				var text = "%s (%s, Niveau %d, XP %d)" % [name, class_Name, level, xp]
				var idx = character_list.add_item(text)
				character_list.set_item_metadata(idx, character)
		else:
			message_label.text = "Erreur: Réponse inattendue"
			print("CharacterSelection: Réponse inattendue ", data)
		message_label.text = "Personnages chargés"
	else:
		message_label.text = "Erreur serveur: " + str(response_code)
		print("CharacterSelection: Erreur ", data)
