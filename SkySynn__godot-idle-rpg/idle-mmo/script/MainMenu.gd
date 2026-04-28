extends Control

var email_input: LineEdit
var password_input: LineEdit
var message_label: Label
var register_button: Button
var login_button: Button
var http_request: HTTPRequest

const SERVER_URL = "http://localhost:3000"  

func _ready():
	email_input = $VBoxContainer/EmailInput
	password_input = $VBoxContainer/PasswordInput
	message_label = $VBoxContainer/MessageLabel
	register_button = $VBoxContainer/RegisterButton
	login_button = $VBoxContainer/LoginButton
	
	http_request = HTTPRequest.new()
	add_child(http_request)
	http_request.request_completed.connect(_on_request_completed)
	
	register_button.pressed.connect(_on_register_pressed)
	login_button.pressed.connect(_on_login_pressed)
	
	message_label.text = ""

func _on_register_pressed():
	var email = email_input.text
	var password = password_input.text
	
	if email == "" or password == "":
		message_label.text = "Veuillez remplir tous les champs"
		return
	
	var data = {"email": email, "password": password}
	var headers = ["Content-Type: application/json"]
	var error = http_request.request(
		SERVER_URL + "/register",
		headers,
		HTTPClient.METHOD_POST,
		JSON.stringify(data)
	)
	if error != OK:
		message_label.text = "Erreur requête: " + str(error)
		return
	message_label.text = "Inscription en cours..."

func _on_login_pressed():
	var email = email_input.text
	var password = password_input.text
	
	if email == "" or password == "":
		message_label.text = "Veuillez remplir tous les champs"
		return
	
	var data = {"email": email, "password": password}
	var headers = ["Content-Type: application/json"]
	var error = http_request.request(
		SERVER_URL + "/login",
		headers,
		HTTPClient.METHOD_POST,
		JSON.stringify(data)
	)
	if error != OK:
		message_label.text = "Erreur requête: " + str(error)
		return
	message_label.text = "Connexion en cours..."

func _on_request_completed(result, response_code, headers, body):
	var json = JSON.new()
	var parse_result = json.parse(body.get_string_from_utf8())
	if parse_result != OK:
		message_label.text = "Erreur JSON: " + json.get_error_message()
		return
	
	var data = json.data
	if typeof(data) != TYPE_DICTIONARY:
		message_label.text = "Erreur: Réponse serveur invalide"
		print("MainMenu: Réponse inattendue =", data)
		return
	
	if data.has("error"):
		message_label.text = "Erreur: " + str(data.error)
		return
	
	if response_code == 201:  # Inscription réussie
		message_label.text = data.message
	elif response_code == 200 && data.has("email"):  # Connexion réussie
		message_label.text = "Connecté ! Bienvenue, " + data.email
		Global.player_data = {
			"email": data.email,
			"id": data.id,
			"sessionId": data.sessionId,
			"xp": data.xp,
			"level": data.level
		}
		print("MainMenu: Connexion réussie, email =", data.email, ", sessionId =", data.sessionId)
		get_tree().change_scene_to_file("res://scene/menu principal/CharacterSelection.tscn")
	else:
		message_label.text = "Erreur serveur: " + str(response_code)
		print("MainMenu: Erreur =", data)
