extends Control

var name_input: LineEdit
var class_option: OptionButton
var confirm_button: Button
var message_label: Label
var http_request: HTTPRequest

const SERVER_URL = "http://localhost:3000" 

func _ready():
	name_input = $VBoxContainer/NameInput
	class_option = $VBoxContainer/ClassOption
	confirm_button = $VBoxContainer/ConfirmButton
	message_label = $VBoxContainer/MessageLabel
	
	http_request = HTTPRequest.new()
	add_child(http_request)
	http_request.request_completed.connect(_on_request_completed)
	
	confirm_button.pressed.connect(_on_confirm_pressed)
	
	class_option.add_item("Guerrier")
	class_option.add_item("Mage")
	class_option.add_item("Archer")
	
	message_label.text = ""

func _on_confirm_pressed():
	var name = name_input.text.strip_edges()
	var class_idx = class_option.selected
	if name == "" or class_idx == -1:
		message_label.text = "Entrez un nom et sélectionnez une classe"
		return
	
	var character_class = class_option.get_item_text(class_idx)
	var data = {
		"userEmail": Global.player_data.email,
		"name": name,
		"class": character_class
	}
	var headers = ["Content-Type: application/json"]
	var error = http_request.request(
		SERVER_URL + "/character",
		headers,
		HTTPClient.METHOD_POST,
		JSON.stringify(data)
	)
	if error != OK:
		message_label.text = "Erreur requête: " + str(error)
		return
	message_label.text = "Création personnage..."

func _on_request_completed(result, response_code, headers, body):
	var json = JSON.new()
	var parse_result = json.parse(body.get_string_from_utf8())
	if parse_result != OK:
		message_label.text = "Erreur JSON: " + json.get_error_message()
		return
	
	var data = json.data
	if data.get("error"):
		message_label.text = "Erreur: " + str(data.error)
		return
	
	if response_code == 201:  # Personnage créé
		message_label.text = data.message
		get_tree().change_scene_to_file("res://scene/menu principal/CharacterSelection.tscn")
	else:
		message_label.text = "Erreur serveur: " + str(response_code)
