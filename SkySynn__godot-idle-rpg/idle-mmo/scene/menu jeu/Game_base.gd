extends Control

var name_label: Label
var players_label: Label
var gold_label: Label
var gems_label: Label
var map_button: Button
var personnage_button: Button
var inventaire_button: Button
var recolte_button: Button
var craft_button: Button
var market_button: Button
var vendeur_button: Button
var combat_button: Button
var familier_button: Button
var guilde_button: Button
var campagne_button: Button
var heartbeat_request: HTTPRequest
var player_count_request: HTTPRequest
var zones_request: HTTPRequest
var menu_instances: Dictionary = {}  # Stocke les instances de menus par nom
var client_zones: Array = ["Forêt", "Village", "Montagne"]  # Zones côté client

const SERVER_URL = "http://localhost:3000"  

func _ready():
	name_label = $HBoxContainer/TextureRect/NameLabel
	gold_label = $HBoxContainer/TextureRect/GoldLabel
	gems_label = $HBoxContainer/TextureRect/GemsLabel
	players_label = $PanelDroite/TextureRect/PlayersLabel
	map_button = $HBoxContainer/TextureRect/MapButton
	personnage_button = $PanelDroite/TextureRect/PersonnageButton
	inventaire_button = $PanelDroite/TextureRect/inventaireButton
	recolte_button = $PanelDroite/TextureRect/RécolteButton
	craft_button = $PanelDroite/TextureRect/CraftButton
	market_button = $PanelDroite/TextureRect/marketButton
	vendeur_button = $PanelDroite/TextureRect/vendeurButton
	combat_button = $PanelDroite/TextureRect/combatButton
	familier_button = $PanelDroite/TextureRect/familierButton
	guilde_button = $PanelDroite/TextureRect/guildeButton
	campagne_button = $PanelDroite/TextureRect/campagneButton
	
	# Affiche informations du personnage
	if Global.selected_character.is_empty():
		print("GameBase: Erreur - Aucun personnage sélectionné")
		return
	
	var character = Global.selected_character
	name_label.text = character.get("name", "Inconnu")
	gold_label.text = "Or: " + str(character.get("gold", 0))
	gems_label.text = "Gemmes: " + str(character.get("gems", 0))
	
	# Connecte boutons
	map_button.pressed.connect(_on_map_button_pressed)
	
	# Requête HTTP
	heartbeat_request = HTTPRequest.new()
	player_count_request = HTTPRequest.new()
	zones_request = HTTPRequest.new()
	add_child(heartbeat_request)
	add_child(player_count_request)
	add_child(zones_request)
	heartbeat_request.request_completed.connect(_on_heartbeat_completed)
	player_count_request.request_completed.connect(_on_player_count_completed)
	zones_request.request_completed.connect(_on_zones_completed)
	
	# Crée Timer
	if not has_node("Timer"):
		var timer = Timer.new()
		timer.name = "Timer"
		timer.wait_time = 5.0
		timer.autostart = true
		timer.timeout.connect(_on_timer_timeout)
		add_child(timer)
	
	# Vérifie les zones
	check_zones()
	_send_heartbeat()
	_update_player_count()
	print("player_data:", Global.player_data)
	print("selected_character:", Global.selected_character)

func check_zones():
	var error = zones_request.request(SERVER_URL + "/zones")
	if error != OK:
		print("GameBase: Erreur requête zones =", error)

func _on_zones_completed(result, response_code, headers, body):
	var json = JSON.new()
	if json.parse(body.get_string_from_utf8()) != OK:
		print("GameBase: Erreur JSON zones")
		return
	var server_zones = json.data
	
	if response_code == 200:
		# Crée des copies pour ne pas modifier les originaux
		var sorted_server_zones = server_zones.duplicate()
		var sorted_client_zones = client_zones.duplicate()
		sorted_server_zones.sort()
		sorted_client_zones.sort()
		if sorted_server_zones != sorted_client_zones:
			print("GameBase: Incohérence des zones, serveur =", server_zones, ", client =", client_zones)
		else:
			print("GameBase: Zones vérifiées, cohérentes")
	else:
		print("GameBase: Erreur récupération zones, code =", response_code, ", data =", server_zones)

func instantiate_menu(menu_name: String, scene_path: String, signal_name: String = "", callback: Callable = Callable()):
	# Supprime toutes les instances existantes
	for existing_menu in menu_instances.keys():
		if menu_instances.has(existing_menu) and is_instance_valid(menu_instances[existing_menu]):
			menu_instances[existing_menu].queue_free()
			menu_instances.erase(existing_menu)
	
	# Charge et instancie la scène
	var menu_scene = load(scene_path) as PackedScene
	if not menu_scene:
		print("GameBase: Erreur - Impossible de charger ", scene_path)
		return
	
	var menu_instance = menu_scene.instantiate()
	if not menu_instance:
		print("GameBase: Erreur - Impossible d’instancier ", scene_path)
		return
	
	# Ajoute l’instance à l’arborescence
	add_child(menu_instance)
	menu_instances[menu_name] = menu_instance
	
	# Connecte un signal si spécifié
	if signal_name and menu_instance.has_signal(signal_name) and callback:
		menu_instance.connect(signal_name, callback)
	
	print("GameBase: Menu ", menu_name, " instancié")

func _on_map_button_pressed():
	instantiate_menu("map", "res://scene/menu jeu/map.tscn", "zone_updated", _on_zone_updated)

func _on_personnage_button_pressed():
	instantiate_menu("personnage", "res://scene/menu jeu/instance/PersonnageStats.tscn", "stats_updated", _on_stats_updated)

func _on_inventaire_button_pressed():
	instantiate_menu("inventaire", "res://scene/menu jeu/instance/Inventaire.tscn", "inventory_updated", _on_inventory_updated)

func _on_recolte_button_pressed():
	instantiate_menu("recolte", "res://scene/menu jeu/instance/Recolte.tscn", "recolte_updated", _on_recolte_updated)

func _on_craft_button_pressed():
	instantiate_menu("craft", "res://scene/menu jeu/instance/Craft.tscn", "craft_updated", _on_craft_updated)

func _on_market_button_pressed():
	instantiate_menu("market", "res://scene/menu jeu/instance/Market.tscn", "market_updated", _on_market_updated)

func _on_vendeur_button_pressed():
	instantiate_menu("vendeur", "res://scene/menu jeu/instance/Vendeur.tscn", "vendeur_updated", _on_vendeur_updated)

func _on_combat_button_pressed():
	instantiate_menu("combat", "res://scene/menu jeu/instance/Combat.tscn", "combat_updated", _on_combat_updated)

func _on_familier_button_pressed():
	instantiate_menu("familier", "res://scene/menu jeu/instance/Familier.tscn", "familier_updated", _on_familier_updated)

func _on_guilde_button_pressed():
	instantiate_menu("guilde", "res://scene/menu jeu/instance/Guilde.tscn", "guilde_updated", _on_guilde_updated)

func _on_campagne_button_pressed():
	instantiate_menu("campagne", "res://scene/menu jeu/instance/Campagne.tscn", "campagne_updated", _on_campagne_updated)

func _on_zone_updated(zone: Dictionary):
	Global.selected_character.zone = zone
	print("GameBase: Zone mise à jour =", zone.name)
	if menu_instances.has("map") and is_instance_valid(menu_instances["map"]):
		menu_instances["map"].queue_free()
		menu_instances.erase("map")

func _on_stats_updated(data: Dictionary):
	# Met à jour les métiers
	if data.has("gathering_professions"):
		Global.selected_character.gathering_professions = data.gathering_professions
	if data.has("crafting_professions"):
		Global.selected_character.crafting_professions = data.crafting_professions
	print("GameBase: Stats mises à jour =", data)
	if menu_instances.has("personnage") and is_instance_valid(menu_instances["personnage"]):
		menu_instances["personnage"].queue_free()
		menu_instances.erase("personnage")

func _on_inventory_updated(data: Dictionary):
	print("GameBase: Inventaire mis à jour =", data)
	if menu_instances.has("inventaire") and is_instance_valid(menu_instances["inventaire"]):
		menu_instances["inventaire"].queue_free()
		menu_instances.erase("inventaire")

func _on_recolte_updated(data: Dictionary):
	# Met à jour l’inventaire et les métiers après récolte
	if data.has("inventory"):
		Global.selected_character.inventory = data.inventory
	if data.has("gathering_professions"):
		Global.selected_character.gathering_professions = data.gathering_professions
	print("GameBase: Récolte mise à jour =", data)
	if menu_instances.has("recolte") and is_instance_valid(menu_instances["recolte"]):
		menu_instances["recolte"].queue_free()
		menu_instances.erase("recolte")

func _on_craft_updated(data: Dictionary):
	print("GameBase: Craft mis à jour =", data)
	if menu_instances.has("craft") and is_instance_valid(menu_instances["craft"]):
		menu_instances["craft"].queue_free()
		menu_instances.erase("craft")

func _on_market_updated(data: Dictionary):
	print("GameBase: Marché mis à jour =", data)
	if menu_instances.has("market") and is_instance_valid(menu_instances["market"]):
		menu_instances["market"].queue_free()
		menu_instances.erase("market")

func _on_vendeur_updated(data: Dictionary):
	print("GameBase: Vendeur mis à jour =", data)
	if menu_instances.has("vendeur") and is_instance_valid(menu_instances["vendeur"]):
		menu_instances["vendeur"].queue_free()
		menu_instances.erase("vendeur")

func _on_combat_updated(data: Dictionary):
	print("GameBase: Combat mis à jour =", data)
	if menu_instances.has("combat") and is_instance_valid(menu_instances["combat"]):
		menu_instances["combat"].queue_free()
		menu_instances.erase("combat")

func _on_familier_updated(data: Dictionary):
	print("GameBase: Familier mis à jour =", data)
	if menu_instances.has("familier") and is_instance_valid(menu_instances["familier"]):
		menu_instances["familier"].queue_free()
		menu_instances.erase("familier")

func _on_guilde_updated(data: Dictionary):
	print("GameBase: Guilde mise à jour =", data)
	if menu_instances.has("guilde") and is_instance_valid(menu_instances["guilde"]):
		menu_instances["guilde"].queue_free()
		menu_instances.erase("guilde")

func _on_campagne_updated(data: Dictionary):
	print("GameBase: Campagne mise à jour =", data)
	if menu_instances.has("campagne") and is_instance_valid(menu_instances["campagne"]):
		menu_instances["campagne"].queue_free()
		menu_instances.erase("campagne")

func _on_timer_timeout():
	_send_heartbeat()
	_update_player_count()

func _send_heartbeat():
	if not Global.player_data.has("sessionId"):
		print("GameBase: Erreur - sessionId non défini")
		return
	
	if heartbeat_request.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		print("GameBase: Heartbeat en attente, skip")
		return
	
	var data = {"sessionId": Global.player_data.sessionId}
	var headers = ["Content-Type: application/json"]
	var error = heartbeat_request.request(
		SERVER_URL + "/heartbeat",
		headers,
		HTTPClient.METHOD_POST,
		JSON.stringify(data)
	)
	if error != OK:
		print("GameBase: Erreur heartbeat =", error)

func _update_player_count():
	if player_count_request.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		print("GameBase: PlayerCount en attente, skip")
		return
	
	var error = player_count_request.request(SERVER_URL + "/playerCount")
	if error != OK:
		print("GameBase: Erreur requête playerCount =", error)

func _on_heartbeat_completed(result, response_code, headers, body):
	var json = JSON.new()
	if json.parse(body.get_string_from_utf8()) != OK:
		print("GameBase: Erreur JSON heartbeat")
		return
	var data = json.data
	
	if response_code == 200 && data.has("message") && data.message == "Heartbeat reçu":
		print("GameBase: Heartbeat envoyé avec succès")
	elif response_code == 404:
		print("GameBase: Erreur heartbeat =", data.error)
		get_tree().change_scene_to_file("res://scene/menu principal/MainMenu.tscn")
	else:
		print("GameBase: Erreur heartbeat, code =", response_code, ", data =", data)

func _on_player_count_completed(result, response_code, headers, body):
	var json = JSON.new()
	if json.parse(body.get_string_from_utf8()) != OK:
		print("GameBase: Erreur JSON playerCount")
		return
	var data = json.data
	
	if response_code == 200 && data.has("playerCount"):
		players_label.text = "Joueurs connectés: " + str(data.playerCount)
		print("GameBase: Joueurs connectés =", data.playerCount)
	else:
		print("GameBase: Erreur serveur playerCount =", response_code, ", data =", data)

func _exit_tree():
	# Annule les requêtes actives
	if is_instance_valid(heartbeat_request):
		heartbeat_request.cancel_request()
	if is_instance_valid(player_count_request):
		player_count_request.cancel_request()
	if is_instance_valid(zones_request):
		zones_request.cancel_request()
	# Supprime les instances de menus
	for menu_name in menu_instances:
		if is_instance_valid(menu_instances[menu_name]):
			menu_instances[menu_name].queue_free()
	menu_instances.clear()
