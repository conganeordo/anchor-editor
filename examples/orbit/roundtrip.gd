extends "res://tests/integration/workflow.gd"
## Load in the real editor, scrub the authored takes and save via the session.
func run():
	editor=load("res://editor/main.tscn").instantiate()
	root.add_child(editor)
	await settle()
	var dir=ProjectSettings.globalize_path("res://.local")
	editor.file_action("open",dir.path_join("Orbit.anchor.json"))
	var r=editor.r
	if r.clips.size()!=5:
		print("FAIL could not open Orbit")
		quit(1)
		return
	for name in ["idle","walk","run","jump","combat"]:
		editor.switch_clip(name)
		editor.seek(7)
		await settle()
		expect(editor.stage.geo.size()==11,"layer count")
		for id in [0,1,2,8,5,11]:
			var body=r.layers[9]
			expect(r.warp(body,body.local[body.ids.find(id)]).distance_to(r.points[id].p)<0.05,"jacket "+name)
		if name=="combat":
			expect(r.points[13].p.x>195,"wrist extends at strike")
			await screenshot("orbit_combat")
	editor.switch_clip("idle")
	var target=dir.path_join("Orbit.saved.anchor.json")
	editor.file_action("save",target)
	expect(editor.session.path==target and not editor.dirty,"editor save")
	var saved=editor.Doc.decode(FileAccess.get_file_as_string(target))
	expect(saved.clips.combat.events[0].name=="strike" and saved.clips.size()==5,"saved clips")
	if failures.is_empty(): print("PASS Orbit editor roundtrip")
	quit(int(not failures.is_empty()))
