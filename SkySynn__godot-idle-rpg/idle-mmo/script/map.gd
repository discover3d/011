extends Control

signal zone_updated(zone: Dictionary)

var forest_button: Button
var village_button: Button
var mountain_button: Button
var confirm_button: Button
var message_label: Label
var http_request: HTTPRequest
var selected_zone: Dictionary = {}

const SERVER_URL = "http://localhost:3000" 

func _ready():
	forest_button = $ForestButton
	village_button = $VillageButton
	mountain_button = $MountainButton
	confirm_button = $ConfirmButton
	message_label = $MessageLabel
	
	http_request = HTTPRequest.new()
	add_child(http_request)
	http_request.request_completed.connect(_on_request_completed)
	
	forest_button.pressed.connect(_on_forest_pressed)
	village_button.pressed.connect(_on_village_pressed)
	mountain_button.pressed.connect(_on_mountain_pressed)
	confirm_button.pressed.connect(_on_confirm_pressed)
	
	message_label.text = "Sélectionnez une zone"
	confirm_button.disabled = true

func _on_forest_pressed():
	selected_zone = {"name": "Forêt"}
	message_label.text = "Zone sélectionnée: Forêt"
	confirm_button.disabled = false
	print("Map: Zone Forêt sélectionnée")

func _on_village_pressed():
	selected_zone = {"name": "Village"}
	message_label.text = "Zone sélectionnée: Village"
	confirm_button.disabled = false
	print("Map: Zone Village sélectionnée")

func _on_mountain_pressed():
	selected_zone = {"name": "Montagne"}
	message_label.text = "Zone sélectionnée: Montagne"
	confirm_button.disabled = false
	print("Map: Zone Montagne sélectionnée")

func _on_confirm_pressed():
	if selected_zone.is_empty():
		message_label.text = "Aucune zone sélectionnée"
		return
	
	var character = Global.selected_character
	if character.is_empty():
		message_label.text = "Erreur: Aucun personnage sélectionné"
		return
	
	var data = {
		"characterId": character.id,
		"zone": selected_zone
	}
	var headers = ["Content-Type: application/json"]
	var error = http_request.request(
		SERVER_URL + "/updateZone",
		headers,
		HTTPClient.METHOD_POST,
		JSON.stringify(data)
	)
	if error != OK:
		message_label.text = "Erreur requête: " + str(error)
		print("Map: Erreur requête =", error)
		return
	message_label.text = "Mise à jour de la zone..."

func _on_request_completed(result, response_code, headers, body):
	var json = JSON.new()
	if json.parse(body.get_string_from_utf8()) != OK:
		message_label.text = "Erreur JSON"
		print("Map: Erreur JSON")
		return
	var data = json.data
	
	if response_code == 200 && data.has("message") && data.message == "Zone mise à jour":
		message_label.text = "Zone enregistrée !"
		emit_signal("zone_updated", selected_zone)
		queue_free()
	else:
		message_label.text = "Erreur serveur: " + str(response_code)
		print("Map: Erreur =", data.error if data.get("error") else data)
