extends "res://tests/integration/capsule.gd"

const Lamp=preload("res://examples/lamp/art.gd")
const JOINTS=[[1,3],[1,2],[2,4]]
const HINGES=[Vector2(-40,121),Vector2(-125,-28),Vector2(38,-115)]
const FEET=[Vector2(0,-5),Vector2(-76,96),Vector2(76,96)]

func run():
	output=output.path_join("assistant")
	start_trace("binding")
	var paths=parts()
	var sheet=sheet_fixture(paths)
	editor=load("res://editor/main.tscn").instantiate()
	root.add_child(editor)
	await settle()
	await click(editor.chrome.buttons.new.box.get_center())
	await button("导入图片")
	expect(await pick_path(sheet,[sheet]),"import sheet")
	await split_sheet()
	if failures.is_empty():await verify_default(paths)
	if failures.is_empty():await compare(false)
	if failures.is_empty() and "--playback" in OS.get_cmdline_user_args():
		await animate()
		if failures.is_empty():await deliver()
		if failures.is_empty():print("PASS assisted four-clip playback")
		quit(0 if failures.is_empty() else 1)
		return
	if failures.is_empty():
		await key(KEY_S,true)
		expect(await pick_path(output.path_join("character.anchor.json")),"save")
		await click(editor.chrome.buttons.new.box.get_center())
		paths=Lamp.create(output.path_join("lamp"))
		await click(editor.chrome.buttons["import"].box.get_center())
		expect(await pick_path(paths[0],paths),"lamp import")
		for i in [1,2]:
			await choose_layer(i)
			await button("刚性")
		if failures.is_empty():await compare(true)
	if failures.is_empty():print("PASS assisted binding on split character and lamp")
	quit(0 if failures.is_empty() else 1)

func verify_default(paths):
	phase="scope"
	await click(editor.chrome.buttons["import"].box.get_center())
	expect(await pick_path(paths[0],[paths[0]]),"unrelated layer")
	await choose_layer(1)
	await button("辅助绑定")
	var d=editor.get_node_or_null("BindingAssistant")
	if not d:
		expect(false,"open split group")
		return
	expect(d.checks.size()==4 and not d.checks.back().button_pressed,"unrelated layer excluded")
	await tap(d,d.get_cancel_button())
	expect(editor.r.points.is_empty(),"cancel preview")
	await key(KEY_Z,true)
	expect(editor.r.layers.size()==4,"cancel adds no history")
	await choose_layer(1)
	var start=Time.get_ticks_msec()
	await button("辅助绑定")
	d=editor.get_node_or_null("BindingAssistant")
	if not d:
		expect(false,"open independent anchors")
		return
	await tap(d,d.get_ok_button())
	record_step("binding_time",{},start)
	expect(editor.r.points.size()==3 and editor.r.layers[0].ids.is_empty(),"accept three initial positions")
	await key(KEY_Z,true)
	expect(editor.r.points.is_empty(),"undo independent anchors")

func compare(lamp):
	var tag="lamp" if lamp else "character"
	var points=HINGES if lamp else FEET
	var sets=JOINTS if lamp else [[1],[2],[3]]
	var start_layer=editor.stage.selected
	for assisted in [false,true]:
		phase=tag+("-assistant" if assisted else "-manual")
		var start=Time.get_ticks_msec()
		if assisted:
			await assist(lamp,sets,points)
		else:
			await key(KEY_A)
			for j in sets.size():
				for id in sets[j]:
					await choose_layer(id)
					await click(design(points[j].x+200,points[j].y+200))
			await key(KEY_V)
		record_step("binding_time",{},start)
		if not failures.is_empty():return
		expect(editor.r.points.size()==3,"point count")
		for j in sets.size():
			var matches=0
			for id in editor.r.points.size():
				if editor.r.points[id].p.distance_to(points[j])<0.5 and editor.Bindings.owners(editor.r,id)==sets[j]:
					matches+=1
			expect(matches==1,"position and owners "+str(sets[j]))
		await screenshot(phase+"-bound")
		if not failures.is_empty():return
		for step in (1 if assisted else (6 if lamp else 3)):await key(KEY_Z,true)
		expect(editor.r.points.is_empty() and editor.r.layers.all(func(l):return l.ids.is_empty() and l.local.is_empty()),"undo")
		if not assisted:await choose_layer(start_layer)
		else:
			await key(KEY_Y,true)
			expect(editor.r.points.size()==3,"redo batch")
			if lamp:
				await click(design(160,321),MOUSE_BUTTON_RIGHT)
				await drag(design(238,85),design(277,200))
				var tip=editor.r.layers[4].ids[0]
				var base=editor.r.layers[3].ids[0]
				expect(editor.r.points[tip].p.distance_to(Vector2(77,0))<0.5,"shade follows arm")
				expect(editor.r.points[base].p.distance_to(HINGES[0])<0.5,"base stays fixed")
				for layer in editor.r.layers:
					for i in layer.ids.size():
						var actual=editor.r.warp(layer,layer.local[i])
						var anchor=editor.r.points[layer.ids[i]].p
						expect(actual.distance_to(anchor)<0.5,"art follows "+layer.title+" "+str(i))
				await screenshot("lamp-moved")

func tap(d,b):
	var scroll=d.rows.get_parent()
	if scroll.is_ancestor_of(b):
		scroll.ensure_control_visible(b)
		await settle()
	await window_click(d,b.get_global_rect().get_center())

func assist(lamp,sets,points):
	await button("辅助绑定")
	var d=editor.get_node_or_null("BindingAssistant")
	expect(d!=null,"open assistant")
	if not d:return
	expect(d.plan.items.size()==(5 if lamp else 3),"eligible layers")
	if lamp:
		await tap(d,d.clear)
		expect(d.get_ok_button().disabled,"empty plan")
		await tap(d,d.shared)
		expect(await wait_until(func():return d.shared.text.begins_with("找到"),"shared candidates"),"scan completed")
		await settle()
	if "--review" in OS.get_cmdline_user_args():await screenshot(phase+"-preview")
	for j in sets.size():
		var idx=-1
		for i in d.plan.candidates.size():
			if d.plan.candidates[i].owners.map(func(v):return v.id)==sets[j]:idx=i
		expect(idx>=0,"suggest "+str(sets[j]))
		if idx<0:return
		if lamp:await tap(d,d.checks[idx])
		elif d.current!=idx:await tap(d,d.labels[idx])
		expect(d.current==idx,"focus candidate")
		await window_click(d,d.canvas.global_position+d.screen(points[j]))
		expect(d.plan.candidates[idx].p.distance_to(points[j])<0.5,"adjust candidate")
	expect(editor.r.points.is_empty(),"preview does not mutate rig")
	if "--review" in OS.get_cmdline_user_args():await screenshot(phase+"-review")
	await tap(d,d.get_ok_button())
