extends StaticBody3D
## Forwards interactions on the gate body to the GateNode.


func get_prompt() -> String:
	var g = get_meta("gate", null)
	if g != null and is_instance_valid(g):
		return g.get_prompt()
	return ""


func interact(player: Node) -> void:
	var g = get_meta("gate", null)
	if g != null and is_instance_valid(g):
		g.interact(player)
