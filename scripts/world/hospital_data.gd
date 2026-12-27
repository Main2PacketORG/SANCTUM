class_name HospitalData
extends RefCounted
## Static gameplay layout for the Backrooms (Sketchfab "Backrooms VR" by carlcapu9).
## Floor y = -0.10, hall ceiling y = 2.55, east corridor ceiling y = 2.75.

# --- Spawns / mission coordinates (backrooms floor at y = -0.10) ------------
const PLAYER_SPAWNS: Array = [
	{"pos": Vector3(-64.8, -0.10, 4.2), "yaw": -90.0},
	{"pos": Vector3(-64.8, -0.10, 5.8), "yaw": -90.0},
	{"pos": Vector3(-65.6, -0.10, 4.2), "yaw": -90.0},
	{"pos": Vector3(-65.6, -0.10, 5.8), "yaw": -90.0},
]
const ENEMY_SPAWN := Vector3(-26.0, -0.10, 5.0)

const KEY_CADEADO_POS := Vector3(-0.3, -0.10, 0.3)
const CABINET_POS := Vector3(-8.0, -0.10, 6.72)
const CABINET_YAW := 180.0
const GENERATOR_POS := Vector3(-67.9, -0.10, -1.5)
const GENERATOR_YAW := 90.0
const LOCK_PANEL_POS := Vector3(-68.70, -0.10, 0.2)
const LOCK_PANEL_YAW := 90.0
const KEY_PORTAO_POS := Vector3(-67.2, -0.10, 1.6)
const GATE_POS := Vector3(5.3, -0.10, 5.275)
const GATE_WIDTH := 3.3
# exit box beyond the gate (checked only after gate_open)
const WIN_MIN := Vector3(5.52, -0.6, 3.3)
const WIN_MAX := Vector3(7.0, 2.6, 7.2)

const LOCKER_DEFS: Array = [
	{"pos": Vector3(-68.42, -0.10, 3.6), "yaw": 90.0},
	{"pos": Vector3(-12.0, -0.10, 6.76), "yaw": 180.0},
	{"pos": Vector3(-21.0, -0.10, 0.0), "yaw": -90.0},
]

const BATTERY_POS: Array = [
	Vector3(-62.0, -0.10, 2.5),
	Vector3(-42.0, -0.10, 0.0),
	Vector3(-28.0, -0.10, -2.0),
	Vector3(-5.5, -0.10, 5.0),
	Vector3(1.5, -0.10, 2.0),
]

const NOTE_DEFS: Array = [
	{"pos": Vector3(-62.5, -0.10, 6.4), "title": "Diário do Nível 0 — Dia 3", "text": "O zumbido das lâmpadas não para. Já andei quilômetros e os corredores são sempre os mesmos: papel de parede amarelo, carpete úmido, teto baixo. Não há janelas. Não há portas de verdade."},
	{"pos": Vector3(-44.0, -0.10, 1.0), "title": "Aviso Rabiscado", "text": "Se o carpete estiver molhado, não olhe para baixo. Se ouvir algo arrastando atrás de você, não corra. Apague a lanterna e fique quieto."},
	{"pos": Vector3(-30.0, -0.10, 0.5), "title": "Bilhete na Parede", "text": "A chave da sala de descanso está lá dentro. O cadeado do armário do corredor leste guarda o que precisa para religar a energia. O gerador fica no galpão oeste."},
	{"pos": Vector3(-10.0, -0.10, 5.8), "title": "Anotação de Exploração", "text": "As luzes de emergência são vermelhas. Quando o gerador liga, as lâmpadas do teto acendem todas de uma vez — e ele também vê melhor. Pense antes de ligar."},
	{"pos": Vector3(0.6, -0.10, -1.0), "title": "Aviso Final", "text": "O portão leste é a única saída que ainda fecha. A chave fica ao lado do gerador. Atravesse e não olhe para trás."},
]

const ROOM_DEFS: Array = [
	{"name": "Sala de Descanso", "rect": Rect2(-3.2, -2.2, 6.0, 5.7)},
	{"name": "Corredor Leste", "rect": Rect2(-17.0, 3.2, 24.0, 4.2)},
	{"name": "Galpão Oeste", "rect": Rect2(-69.2, -4.6, 14.4, 20.2)},
	{"name": "Hall Central", "rect": Rect2(-54.8, -4.6, 17.0, 20.2)},
	{"name": "Hall Leste", "rect": Rect2(-37.8, -4.6, 17.1, 20.2)},
	{"name": "Setor Leste", "rect": Rect2(-20.7, -4.6, 14.0, 20.2)},
]

# Base positions on the floor; HospitalMap adds the ceiling offset.
const LIGHT_MAINS: Array = [
	Vector3(-66.0, -0.10, 3.0), Vector3(-63.0, -0.10, 7.5), Vector3(-58.0, -0.10, 0.5),
	Vector3(-57.0, -0.10, 11.0), Vector3(-50.0, -0.10, 0.5), Vector3(-49.0, -0.10, 8.5),
	Vector3(-44.0, -0.10, 1.5), Vector3(-42.5, -0.10, 11.0), Vector3(-35.0, -0.10, 1.0),
	Vector3(-32.0, -0.10, 5.0), Vector3(-30.0, -0.10, 9.0), Vector3(-26.0, -0.10, 1.0),
	Vector3(-25.0, -0.10, 7.5), Vector3(-23.0, -0.10, 12.0), Vector3(-14.0, -0.10, 5.25),
	Vector3(-9.0, -0.10, 5.25), Vector3(-4.0, -0.10, 5.25), Vector3(1.0, -0.10, 5.25),
	Vector3(5.0, -0.10, 5.25), Vector3(-0.5, -0.10, 0.5),
]
const LIGHT_EMERGENCY: Array = [
	Vector3(-67.5, -0.10, 5.5), Vector3(-60.5, -0.10, 12.0), Vector3(-50.0, -0.10, 5.0),
	Vector3(-45.0, -0.10, 12.0), Vector3(-34.0, -0.10, -2.5), Vector3(-27.0, -0.10, 5.0),
	Vector3(-23.0, -0.10, 10.0), Vector3(-12.0, -0.10, 5.25), Vector3(-2.0, -0.10, 5.25),
	Vector3(4.6, -0.10, 5.25), Vector3(-0.5, -0.10, -0.8),
]

const PROP_DEFS: Array = [
	{"model": "props/metal_office_desk", "pos": Vector3(-66.6, -0.10, 2.75), "yaw": 90.0, "h": 0.78, "solid": true, "w": 1.4, "d": 0.7},
	{"model": "props/metal_stool_01", "pos": Vector3(-65.7, -0.10, 2.75), "yaw": 25.0, "h": 0.48, "solid": false},
	{"model": "props/wooden_table_02", "pos": Vector3(-67.2, -0.10, 8.2), "yaw": 90.0, "h": 0.75, "solid": true, "w": 1.2, "d": 0.7},
	{"model": "props/metal_tool_chest", "pos": Vector3(-67.7, -0.10, -3.7), "yaw": 0.0, "h": 1.0, "solid": true, "w": 1.0, "d": 0.55},
	{"model": "props/tool_cart", "pos": Vector3(-66.0, -0.10, -3.5), "yaw": 10.0, "h": 0.95, "solid": false},
	{"model": "props/cardboard_box_01", "pos": Vector3(-68.0, -0.10, -3.9), "yaw": 25.0, "h": 0.55, "solid": false},
	{"model": "props/metal_toolbox", "pos": Vector3(-67.8, -0.10, -0.9), "yaw": 35.0, "h": 0.22, "solid": false},
	{"model": "props/adjustable_wrench", "pos": Vector3(-67.0, -0.10, -1.2), "yaw": 40.0, "h": 0.03, "solid": false},
	{"model": "props/metal_trash_can", "pos": Vector3(-67.9, -0.10, 0.9), "yaw": 0.0, "h": 0.7, "solid": false},
	{"model": "props/industrial_storage_cart", "pos": Vector3(-66.0, -0.10, 7.0), "yaw": 80.0, "h": 1.0, "solid": false},
	{"model": "props/korean_fire_extinguisher_01", "pos": Vector3(-9.3, -0.10, 6.82), "yaw": 180.0, "h": 0.6, "solid": false},
	{"model": "props/WetFloorSign_01", "pos": Vector3(-3.5, -0.10, 4.0), "yaw": 20.0, "h": 0.7, "solid": false},
	{"model": "props/drawer_cabinet", "pos": Vector3(-36.45, -0.10, 2.0), "yaw": 90.0, "h": 1.1, "solid": true, "w": 0.9, "d": 0.5},
	{"model": "props/metal_trash_can", "pos": Vector3(-27.0, -0.10, -3.6), "yaw": 0.0, "h": 0.7, "solid": false},
	{"model": "props/GreenChair_01", "pos": Vector3(1.35, -0.10, -1.2), "yaw": -120.0, "h": 0.85, "solid": false},
	{"model": "props/cardboard_box_01", "pos": Vector3(1.7, -0.10, 2.5), "yaw": 12.0, "h": 0.5, "solid": false},
	{"model": "props/medical_box", "pos": Vector3(0.9, -0.10, 2.85), "yaw": 15.0, "h": 0.28, "solid": false},
]


static func room_name_at(pos: Vector3) -> String:
	var p2 := Vector2(pos.x, pos.z)
	for r in ROOM_DEFS:
		var rect: Rect2 = r["rect"]
		if rect.has_point(p2):
			return str(r["name"])
	return "Nível 0"
