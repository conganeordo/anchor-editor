extends RefCounted
const RigidDrag=preload("res://editor/rigging/rigid_drag.gd")

static func select_pin(host,id):
	var owners=host.Bindings.owners(host.r,id)
	if not owners.is_empty() and host.stage.selected not in owners:
		var group=host.stage.multi.duplicate()
		host.select(owners[0])
		host.stage.multi.assign(group)
	host.panels.tab=0
	host.panels.folded_sections["锚点"]=false
	host.panels.stale=true
	host.focus_point(id)

# A rejected movement must not clear redo or leave an empty undo step.
static func finish_motion(host,prior):
	if prior!=null:
		host.session.remember(prior)
		host.drag_started=true
	if host.auto_key and host.animating: host.record()
	else: host.refresh("已调整姿势 · 换帧或播放前按 K 记录" if host.animating else "已调整摆放")

static func _gui_input(host,e):
	if host.dialog_open or host.exporting: return
	if e is InputEventMouseButton and e.pressed:
		host.timeline.detach()
		if host.get_viewport().gui_get_focus_owner(): host.get_viewport().gui_release_focus()
	if not (e is InputEventMouseMotion or e is InputEventMouseButton): return
	var m=e.position
	var p=host.stage.world(m-host.stage.position)
	if host.dragging=="refine":
		if e is InputEventMouseMotion:host.refine.preview(host,p)
		elif e.button_index==MOUSE_BUTTON_LEFT and not e.pressed:host.refine.finish(host,p)
		elif e.button_index==MOUSE_BUTTON_RIGHT and e.pressed:host.refine.cancel(host)
		return
	if host.dragging=="handle":
		if e is InputEventMouseMotion:
			host.stage.handles.preview(host.stage,p,e.ctrl_pressed)
			host.message="旋转 %.1f°"%host.stage.handles.current if host.stage.handles.prop=="turn" else "缩放 %.1f%%"%(host.stage.handles.current*100)
			host.queue_redraw()
		elif e.button_index==MOUSE_BUTTON_LEFT and not e.pressed:
			host.dragging=""
			host.stage.handles.finish(host,true)
		return
	if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT and e.pressed and host.stage.get_rect().has_point(m) and host.stage.handles.begin(host.stage,p):
		host.playing=false
		host.dragging="handle"
		return
	if host.snap: p=p.snapped(Vector2(8,8))
	if e is InputEventMouseMotion:
		# A release outside the window may be missing. Never move the previous
		# selection on the way to the next press.
		if host.dragging in ["pin","multi","rigid","image"] and not (e.button_mask & MOUSE_BUTTON_MASK_LEFT):
			host.dragging=""
			host.panels.stale=true
			host.indicators.queue_redraw()
		motion(host,e,m,p)
		return
	if not e is InputEventMouseButton: return
	if not e.pressed:
		# Quick drags can deliver the release before any intermediate motion.
		if host.dragging in ["pin","multi","rigid","image"]:
			if e.button_index!=MOUSE_BUTTON_LEFT: return
			if not p.is_equal_approx(host.last_pos): motion(host,e,m,p)
		if host.dragging in ["pin","multi","rigid"] and host.drag_started: host.panels.stale=true
		if host.dragging=="box":
			for k in host.r.points.size():
				if host.stage.box.abs().has_point(host.r.points[k].p) and not host.r.points[k].fixed and not host.r.points[k].get("locked",false) and not host.locked_point(k): host.stage.multi.append(k)
			host.stage.box=Rect2()
			host.refresh("框选了 %d 个可动点，拖动其中任意点一起移动"%host.stage.multi.size())
		host.dragging=""
		host.indicators.queue_redraw()
		return
	if e.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		var dir=1 if e.button_index==MOUSE_BUTTON_WHEEL_UP else -1
		if host.stage.get_rect().has_point(m):
			host.auto_fit=false
			host.stage.zoom=clampf(host.stage.zoom*pow(1.15,dir),0.08,8)
			host.stage.pan=m-host.stage.position-host.stage.size*0.5-p*host.stage.zoom
			host.stage.queue_redraw()
		host.queue_redraw()
		return
	if e.button_index==MOUSE_BUTTON_LEFT:
		var action=host.chrome.hit(m)
		if not action.is_empty():
			if action.enabled: action["call"].call()
			host.queue_redraw()
			return
	if not host.stage.get_rect().has_point(m): return
	if (host.relations.picking or e.alt_pressed) and e.button_index==MOUSE_BUTTON_LEFT:
		host.relations.inspect(host,p)
		return
	host.last_pos=p
	host.down_at=m
	host.drag_started=false
	host.grab_offset=Vector2.ZERO
	if e.button_index==MOUSE_BUTTON_LEFT and e.shift_pressed and host.tool==0:
		host.playing=false
		host.dragging="box"
		host.stage.box=Rect2(p,Vector2.ZERO)
		host.stage.multi.clear()
		return
	if e.button_index==MOUSE_BUTTON_MIDDLE:
		host.dragging="pan"
		return
	if host.tool>=3:
		host.playing=false
		if host.tool==5:
			if e.button_index==MOUSE_BUTTON_LEFT:host.refine.begin(host,p)
		else:host.edit_mesh(p,e.button_index==MOUSE_BUTTON_RIGHT)
		return
	var id=host.stage.nearest(p) if host.stage.pins else -1
	if id not in host.stage.multi: host.stage.multi.clear()
	if e.button_index==MOUSE_BUTTON_RIGHT or host.tool==2:
		if id>=0: host.fix(id)
		return
	if e.button_index!=MOUSE_BUTTON_LEFT: return
	host.playing=false
	host.frame=round(host.frame)
	if host.tool==1:
		host.add_pin(p,id)
	elif id>=0:
		select_pin(host,id)
		if host.locked_point(id):
			host.refresh("关联图层已锁定 · 请先解锁左侧标有 ◆ 的图层")
			return
		if not host.r.points[id].fixed and not host.r.locked(id):
			host.dragging="multi" if host.stage.multi.size()>1 else "pin"
		var hint="拖动将自动记录当前帧" if host.auto_key and host.animating else "拖动锚点，按 K 记录姿势"
		host.refresh("锚点已锁定 · 检查右键锁定或控制轨道" if host.dragging=="" else hint)
	else:
		for i in host.r.draw_order(-1,true):
			var l=host.r.layers[i]
			if not l.visible or l.get('locked',false): continue
			var local=host.stage.local_at(i,p)
			if local==null: continue
			if not preload("res://addons/anchor/core/artwork.gd").hit(l,local): continue
			host.select(i)
			if l.ids.is_empty():
				host.dragging="image"
			elif not l.soft and l.ids.size()>1:
				host.dragging="rigid"
			else:
				var closest=l.ids[0]
				for k in l.ids:
					if p.distance_to(host.r.points[k].p)<p.distance_to(host.r.points[closest].p): closest=k
				if not host.r.points[closest].fixed and not host.r.points[closest].get("locked",false) and not host.locked_point(closest):
					host.stage.active=closest
					host.dragging="pin"
					host.grab_offset=host.r.points[closest].p-p
			return

static func motion(host,e,m,p):
	if host.dragging=="":
		host.chrome.mouse=m
		host.queue_redraw()
	var prior=null
	if host.dragging in ["pin","multi","image","rigid"] and not host.drag_started:
		if m.distance_to(host.down_at)<2: return
		if host.dragging=="image":
			host.remember()
			host.drag_started=true
		else:
			prior=host.snapshot()
		if host.dragging=="image" and host.animating:
			var l=host.r.layers[host.stage.selected]
			host.stage.active=host.add_pivot(l)
			host.grab_offset=host.r.points[host.stage.active].p-host.last_pos
			host.dragging="pin"
			host.channel="p"
	match host.dragging:
		"box":
			host.stage.box.end=p
			host.stage.queue_redraw()
		"multi","rigid":
			var ids=host.stage.multi if host.dragging=="multi" else host.r.layers[host.stage.selected].ids
			if not RigidDrag.move(host,ids,p-host.last_pos): return
			host.channel="pose"
			finish_motion(host,prior)
		"paint": host.paint_at(p)
		"pan":
			host.auto_fit=false
			host.stage.pan+=e.relative
			host.stage.queue_redraw()
		"pin":
			var ids=host.r.rigid_selection([host.stage.active])
			if ids.size()>1:
				if not RigidDrag.move(host,ids,p+host.grab_offset-host.r.points[host.stage.active].p): return
				host.channel="pose"
			else:
				var target=p+host.grab_offset
				var before=host.r.points[host.stage.active].p
				host.r.solve(host.stage.active,target)
				if before.distance_to(host.r.points[host.stage.active].p)<0.01 and before.distance_to(target)>0.5:
					if prior!=null:
						for i in host.r.points.size(): host.r.points[i].p=prior.points[i].p
					host.refresh("锚点受限 · 检查上游、锁定和刚性连接，或拖动图层整体")
					return
			if host.channel!="p": host.channel="pose"
			finish_motion(host,prior)
		"image":
			host.r.layers[host.stage.selected].origin+=p-host.last_pos
			host.refresh()
	host.last_pos=p

static func _input(host,e):
	if not e is InputEventKey or not e.pressed or e.echo or host.exporting or host.dialog_open or host.dragging!="": return
	if host.get_viewport().gui_get_focus_owner() is LineEdit:
		if host.get_viewport().gui_get_focus_owner()==host.panels.search and e.keycode==KEY_ESCAPE:
			host.panels.search.clear()
			host.panels.search.release_focus()
			host.panels.stale=true
			host.get_viewport().set_input_as_handled()
		return
	if e.keycode==KEY_ESCAPE and host.relations.picking:
		host.relations.toggle(host)
		host.get_viewport().set_input_as_handled()
		return
	if e.keycode==KEY_TAB and not e.ctrl_pressed:
		host.get_viewport().set_input_as_handled()
		host.focus_mode()

static func _unhandled_key_input(host,e):
	if host.get_viewport().gui_get_focus_owner() is LineEdit: return
	if e is InputEventKey and e.pressed and e.keycode==KEY_ESCAPE and host.dragging=="refine":
		host.refine.cancel(host)
		host.get_viewport().set_input_as_handled()
		return
	if e is InputEventKey and e.pressed and e.keycode==KEY_ESCAPE and host.dragging=="handle":
		host.dragging=""
		host.stage.handles.finish(host,false)
		return
	if not e is InputEventKey or host.dialog_open or host.exporting or host.dragging!="" or not e.pressed or e.echo: return
	if e.ctrl_pressed:
		match e.keycode:
			KEY_C: host.copy_key()
			KEY_V: host.paste_key()
			KEY_D: host.duplicate_layer()
			KEY_Z: host.back(host.history,host.future)
			KEY_Y: host.back(host.future,host.history)
			KEY_S: host.save_project(e.shift_pressed)
			KEY_N: host.new_project()
			KEY_E: host.browse("sequence")
			KEY_P: host.command_palette()
			KEY_F: host.find_layer()
			KEY_O: host.browse("open")
		return
	match e.keycode:
		KEY_F1: host.show_help()
		KEY_F2: host.reference.toggle()
		KEY_F3: host.reference.settings()
		KEY_F4: preload("../animation/contacts.gd").show(host)
		KEY_SPACE: host.toggle_play()
		KEY_K: host.timeline.insert_key()
		KEY_A: host.set_tool(1)
		KEY_V: host.set_tool(0)
		KEY_F: host.set_tool(2)
		KEY_M: host.toggle_mesh()
		KEY_R: host.toggle_handles()
		KEY_LEFT: host.seek(round(host.frame)-1)
		KEY_RIGHT: host.seek(round(host.frame)+1)
		KEY_DELETE:
			if e.shift_pressed and host.r.clips[host.r.current].has("guide"):
				host.remember()
				host.r.clips[host.r.current].erase("guide")
				host.refresh("已删除参考音频")
			elif host.timeline.focused: host.timeline.remove_keys()
			elif host.stage.active>=0: host.remove_point()
