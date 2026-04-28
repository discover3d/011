extends Control

signal recolte_updated(data: Dictionary)

var resource_list: ItemList
var gather_button: Button
var stop_button: Button
var close_button: Button
var message_label: Label
var http_request: HTTPRequest
var selected_resource: Dictionary = {}

const SERVER_URL = "http://localhost:3000" 

func _ready():
	resource_list = $VBoxContainer/ResourceList
	gather_button = $VBoxContainer/GatherButton
	stop_button = $VBoxContainer/StopButton
	close_button = $VBoxContainer/CloseButton
	message_label = $VBoxContainer/MessageLabel
	
	http_request = HTTPRequest.new()
	add_child(http_request)
	http_request.request_completed.connect(_on_request_completed)
	
	gather_button.pressed.connect(_on_gather_pressed)
	stop_button.pressed.connect(_on_stop_pressed)
	close_button.pressed.connect(_on_close_pressed)
	resource_list.item_selected.connect(_on_resource_selected)
	
	load_resources()

func load_resources():
	resource_list.clear()
	message_label.text = "Chargement des ressources..."
	var character = Global.selected_character
	var zone = character.get("zone", {}).get("name", "")
	if not zone:
		message_label.text = "Aucune zone sélectionnée"
		print("Recolte: Aucune zone sélectionnée")
		return
	
	print("Recolte: Requête pour zone =", zone)
	var error = http_request.request(
		SERVER_URL + "/resources/" + zone,
		[],
		HTTPClient.METHOD_GET
	)
	if error != OK:
		message_label.text = "Erreur requête: " + str(error)
		print("Recolte: Erreur requête =", error)

func _on_resource_selected(index: int):
	var resource = resource_list.get_item_metadata(index)
	if selected_resource.has("id") and selected_resource.id == resource.id:
		_on_stop_pressed()
	else:
		# Nouvelle ressource sélectionnée
		selected_resource = resource

func _on_gather_pressed():
	if selected_resource.is_empty():
		message_label.text = "Aucune ressource sélectionnée"
		print("Recolte: Aucune ressource sélectionnée")
		return
	
	var character = Global.selected_character
	var data = {
		"resource_id": selected_resource.id
	}
	var headers = ["Content-Type: application/json"]
	message_label.text = "Démarrage de la récolte : " + selected_resource.name
	gather_button.disabled = true
	stop_button.disabled = false
	print("Recolte: Envoi requête start-gather pour ", selected_resource.name)
	var error = http_request.request(
		SERVER_URL + "/character/" + str(character.id) + "/start-gather",
		headers,
		HTTPClient.METHOD_POST,
		JSON.stringify(data)
	)
	if error != OK:
		message_label.text = "Erreur requête: " + str(error)
		print("Recolte: Erreur requête =", error)

func _on_stop_pressed():
	if selected_resource.is_empty():
		message_label.text = "Aucune récolte en cours"
		print("Recolte: Aucune récolte en cours")
		return
	
	var character = Global.selected_character
	var data = {
		"resource_id": selected_resource.id
	}
	var headers = ["Content-Type: application/json"]
	message_label.text = "Arrêt de la récolte..."
	gather_button.disabled = false
	stop_button.disabled = true
	var temp_resource = selected_resource
	selected_resource = {}
	print("Recolte: Envoi requête stop-gather pour ", temp_resource.name)
	var error = http_request.request(
		SERVER_URL + "/character/" + str(character.id) + "/stop-gather",
		headers,
		HTTPClient.METHOD_POST,
		JSON.stringify(data)
	)
	if error != OK:
		message_label.text = "Erreur requête: " + str(error)
		print("Recolte: Erreur requête =", error)

func _on_request_completed(result, response_code, headers, body):
	var json = JSON.new()
	if json.parse(body.get_string_from_utf8()) != OK:
		message_label.text = "Erreur JSON"
		print("Recolte: Erreur JSON")
		return
	var data = json.data
	
	print("Recolte: Réponse reçue =", data)
	if response_code == 200 && data.has("message") && data.message == "Ressources récupérées":
		if data.resources.size() == 0:
			message_label.text = "Aucune ressource disponible dans cette zone"
			print("Recolte: Aucune ressource disponible")
			return
		for resource in data.resources:
			var character = Global.selected_character
			var gathering = character.get("gathering_professions", {})
			var profession_data = gathering.get(resource.gathering_profession, { "level": 1, "xp": 0 })
			var level = profession_data.get("level", 1)
			var xp = int(profession_data.get("xp", 0))
			var text = "%s (Niveau requis: %d, Votre niveau: %d)" % [resource.name, resource.level_required, level]
			var idx = resource_list.add_item(text)
			resource_list.set_item_metadata(idx, resource)
		message_label.text = "Ressources chargées"
		gather_button.disabled = false
		stop_button.disabled = true
	elif response_code == 200 && data.has("message"):
		if data.message == "Récolte précédente annulée, ajouté à la file d'attente de récolte" || data.message == "Ajouté à la file d'attente de récolte":
			message_label.text = "Récolte automatique démarrée : " + selected_resource.name
		elif data.message == "Récolte arrêtée":
			message_label.text = "Récolte annulée"
	elif response_code == 403 && data.has("error"):
		message_label.text = data.error
		gather_button.disabled = false
		stop_button.disabled = true
		selected_resource = {}
	else:
		message_label.text = "Erreur: " + str(data.error if data.get("error") else "Inconnue")
		print("Recolte: Erreur =", data.error if data.get("error") else data)

func _on_close_pressed():
	if not selected_resource.is_empty():
		_on_stop_pressed()
	queue_free()
