extends StaticBody3D
## Forwards interaction calls from a raycast hit on the door body to its DoorNode.


func get_prompt() -> String:
	var d = get_meta("door", null)
	if d != null and is_instance_valid(d):
		return d.get_prompt()
	return ""


func interact(player: Node) -> void:
	var d = get_meta("door", null)
	if d != null and is_instance_valid(d):
		d.interact(player)
