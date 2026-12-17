extends Control

const Welcome=preload("res://welcome.gd")
const Demo=preload("res://demo.gd")
const Rig=preload("res://rig.gd")
const Doc=preload("res://document.gd")
const Stage=preload("res://stage.gd")
const Chrome=preload("res://ui/chrome.gd")
var chrome=Chrome.new()
var left_pref=220
var right_pref=252
var LEFT=220
var RIGHT=252
var left_hidden=false
var right_hidden=false
var before_focus=[false,false]
var auto_fit=true
var LAST:
	get: return r.duration
var channel="pose"
var curve="linear"
var timeline=preload("res://timeline.gd").new()
const Workspace=preload("res://ui/workspace.gd")
var timeline_pref=232
var timeline_height=232
var use_preferences=false
var onion=false
var output_format="png"
var panels=preload("res://panels.gd").new()
var snap=false
var timer=0.0
var session=preload('res://project_session.gd').new()
var save_next=Callable()
var drag_started=false
var down_at=Vector2.ZERO
var r=Demo.make()
var stage=Stage.new()
var font=SystemFont.new()
var tool=0
var dragging=""
var last_pos=Vector2.ZERO
var frame=0.0
var playing=false
var guide=AudioStreamPlayer.new()
var guide_id=""
var last_playhead=-1.0
var history:
	get: return session.history
var future:
	get: return session.future
var message="拖动锚点摆姿势，右键切换绝对锁定"
var dirty:
	get: return session.dirty()
var dialog_open=false
var auto_key=true
var animating=true
var exporting=false
var show_camera=false
var last_folder=""
var current_job
const RenderSettings=preload("res://render_settings.gd")

func _ready():
	font.font_names=["Microsoft YaHei UI","Microsoft YaHei","Noto Sans CJK SC","Segoe UI"]
	add_child(guide)
	stage.rig=r
	stage.mouse_filter=Control.MOUSE_FILTER_IGNORE
	stage.clip_contents=true
	add_child(stage)
	add_child(timeline)
	timeline.setup(self)
	chrome.setup(self)
	panels.setup(self)
	resized.connect(func():layout(auto_fit))
	get_window().files_dropped.connect(import_files)
	get_tree().auto_accept_quit=false
	if DisplayServer.get_name()=="headless":
		get_window().size=Vector2i(1180,750)
	else:
		get_window().min_size=Vector2i(960,620)
	use_preferences=get_tree().get_script()==null and not Array(OS.get_cmdline_user_args()).any(func(arg):return arg in ["--capture","--test","--compare"])
	if use_preferences: Workspace.load_layout(self)
	layout()
	select(3)
	stage.active=4
	refresh()
	if not session.recovery_entries().is_empty() and "--capture" not in OS.get_cmdline_user_args(): refresh("有自动保存的工程，按 F1 可恢复")
	startup_file(OS.get_cmdline_user_args())
	if "--compare" in OS.get_cmdline_user_args(): call_deferred("compare")
	if "--test" in OS.get_cmdline_user_args(): call_deferred("test")
	if "--capture" in OS.get_cmdline_user_args(): call_deferred("capture")

func startup_file(args):
	for flag in ["--open","--template"]:
		var i=args.find(flag)
		if i<0 or i+1>=args.size(): continue
		var path=args[i+1]
		if not FileAccess.file_exists(path):
			refresh("文件不存在 · "+path)
			return false
		var project=Doc.decode(FileAccess.get_file_as_string(path))
		if project==null:
			refresh("工程格式无效 · "+path)
			return false
		reset_doc(project,path if flag=="--open" else "")
		refresh("已打开 "+path.get_file()+(" 的副本  ·  空格播放" if flag=="--template" else ""))
		return true
	return false

func capture():
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://.local/preview.png")
	if "--preview" in OS.get_cmdline_user_args():
		get_tree().quit()
		return
	for fmt in ["gif","webp","mp4","motion"]:
		if "--"+fmt in OS.get_cmdline_user_args(): output_format=fmt
	await export_frames(ProjectSettings.globalize_path("res://.local"))
	print(message)
	get_tree().quit()

func layout(fit=true):
	if not panels.editor: return
	var available=maxi(0,int(size.x)-400)
	LEFT=0 if left_hidden else clampi(left_pref,188,mini(440,available-(0 if right_hidden else 232)))
	RIGHT=0 if right_hidden else clampi(right_pref,232,mini(460,available-LEFT))
	timeline_height=clampi(timeline_pref,156,maxi(156,int(size.y)-328))
	timeline.position=Vector2(0,size.y-timeline_height)
	timeline.size=Vector2(size.x,timeline_height-Chrome.FOOT)
	timeline.hsplit=maxi(190,LEFT)
	panels.layout()
	stage.position=Vector2(LEFT+1,Chrome.TOP+Chrome.TOOLS)
	stage.size=Vector2(size.x-LEFT-RIGHT-2,size.y-stage.position.y-timeline_height)
	if fit:
		auto_fit=true
		stage.zoom=clampf(minf(stage.size.y/492,stage.size.x/460),0.08,8)
		stage.pan=Vector2.ZERO
	stage.queue_redraw()
	queue_redraw()

func toggle_side(side):
	if side==0: left_hidden=not left_hidden
	else: right_hidden=not right_hidden
	layout(auto_fit)

func focus_mode():
	if left_hidden and right_hidden:
		left_hidden=before_focus[0]
		right_hidden=before_focus[1]
	else:
		before_focus=[left_hidden,right_hidden]
		left_hidden=true
		right_hidden=true
	layout(auto_fit)

func canvas_zoom(factor):
	auto_fit=false
	var prior=stage.zoom
	stage.zoom=clampf(prior*factor,0.08,8)
	stage.pan*=stage.zoom/prior
	stage.queue_redraw()
	queue_redraw()

func reset_workspace():
	Workspace.reset(self)

func find_layer():
	if left_hidden: toggle_side(0)
	panels.search.grab_focus()
	panels.search.select_all()

func new_project():
	confirm_change(func(): reset_doc(Rig.new()))

func file_menu():
	var menu=PopupMenu.new()
	menu.name="FileActions"
	add_child(menu)
	var entries=file_actions()
	for entry in entries: menu.add_icon_item(Chrome.Icons.get_icon(entry[0]),entry[1])
	menu.id_pressed.connect(func(i): entries[i][2].call_deferred())
	menu.popup_hide.connect(menu.queue_free)
	menu.position=Vector2i(get_screen_transform()*chrome.buttons.more.box.end-Vector2(28,0))
	menu.popup()

func file_actions():
	return [
		["save_as","另存为   Ctrl+Shift+S",save_project.bind(true)],
		["sample","打开内置示例",func(): confirm_change(func(): reset_doc(Demo.make()))],
		["recover","恢复自动保存的副本",recovery_dialog],
		["fit","重置工作区布局",reset_workspace],
		["help","最近工程与帮助   F1",show_help]]

func command_palette():
	if dialog_open or exporting: return
	playing=false
	dialog_open=true
	var palette=preload("res://ui/commands.gd").new()
	add_child(palette)
	palette.open(self)

func _get_tooltip(at):
	var entry=chrome.hit(at)
	return entry.get("tip","")

func select(i):
	stage.handles.visible=false
	timeline.pinned=false
	stage.multi.clear()
	if tool>=3: tool=0
	panels.stale=true
	stage.selected=i
	stage.active=-1
	stage.queue_redraw()
	queue_redraw()

func refresh(msg=""):
	r.cursor=frame
	if msg!="": message=msg
	stage.rig=r
	stage.camera_frame=RenderSettings.bounds(RenderSettings.get_for(r)) if show_camera else Rect2()
	stage.refresh()
	queue_redraw()

func snapshot():
	return [r.points.duplicate(true),r.layers.duplicate(true),r.clips.duplicate(true),r.mode,frame,stage.selected,stage.active,r.current,animating,channel]

func remember():
	playing=false
	panels.stale=true
	session.remember(snapshot())

func back(src,dst):
	if src.is_empty(): return
	playing=false
	panels.stale=true
	var s=session.transfer(src,dst,snapshot())
	stage.ghosts.clear()
	timeline.detach()
	r.points=s[0]
	r.layers=s[1]
	r.clips=s[2]
	r.current=s[7]
	animating=s[8]
	channel=s[9]
	r.mode=s[3]
	frame=s[4]
	select(s[5])
	stage.active=s[6]
	refresh("已恢复编辑状态")

func reset_doc(next,file="",unsaved=false):
	playing=false
	timer=0
	session.reset(file,unsaved)
	Welcome.add(file)
	panels.search.clear()
	panels.collapsed.clear()
	panels.tab=0
	panels.stale=true
	r=next
	animating=not r.keys.is_empty() or r.clips[r.current].has('rest')
	channel='pose'
	stage.ghosts.clear()
	timeline.reset()
	frame=next.cursor
	tool=0
	select(r.layers.size()-1)
	layout()
	refresh("选择图层，按 A 在图上添加锚点")

func fit_keys():
	for s in r.poses():
		while s.p.size()<r.points.size(): s.p.append(r.points[s.p.size()].p)
		while s.v.size()<r.layers.size(): s.v.append(0)

func ensure_record_base():
	if r.clips[r.current].has("rest"): return
	if history.is_empty():
		r.ensure_rest()
		return
	var prev=session.previous()
	if prev[0].size()!=r.points.size() or prev[1].size()!=r.layers.size() or prev[7]!=r.current:
		r.ensure_rest()
		return
	r.ensure_rest({"p":prev[0].map(func(a):return a.p),"v":prev[1].map(func(l):return l.variant)})

func record():
	animating=true
	ensure_record_base()
	frame=round(frame)
	var obj=subject()
	if obj!=null:
		var track=r.Motion.track(obj,r.current,channel,true)
		var default_value=r.Motion.DEFAULTS[channel]
		var prior_value=obj.get(channel,default_value)
		if not history.is_empty():
			var previous=session.previous()
			var prior=previous[0] if channel=="p" else previous[1]
			var idx=stage.active if channel=="p" else stage.selected
			if idx>=0 and idx<prior.size(): prior_value=prior[idx].get(channel,default_value)
			elif channel=="p" and idx>=0: prior_value=r.clips[r.current].rest.p[idx]
		if channel in ["opacity","turn","magnify"] and not obj.has("base_"+channel):
			obj["base_"+channel]=prior_value
		var interpolation="step" if channel=="variant" else curve
		if track.is_empty() and frame>0: r.Motion.put(track,0,prior_value,interpolation)
		for k in track:
			if k.t==int(frame): interpolation=k.curve
		r.Motion.put(track,int(frame),obj.get(channel,default_value),interpolation)
	else:
		var value=r.pose()
		value.curve=r.keys.get(int(frame),{}).get("curve",curve)
		r.keys[int(frame)]=value
	refresh("已记录第 %d 帧"%frame)
	timeline.reveal()

func seek(t):
	if not playing and dragging=="": panels.stale=true
	frame=clampf(t,0,LAST)
	r.sample(frame)
	refresh()
	ghosts()

func toggle_play():
	animating=true
	playing=not playing
	stage.ghosts.clear()
	if playing and frame>=LAST: seek(0)
	if not playing: seek(round(frame))
	queue_redraw()

func _process(dt):
	panels.update()
	timer+=dt
	if not session.pending: timer=0
	if timer>=30 and session.pending and not playing and not exporting and dragging=="":
		autosave()
	if playing:
		var next=fposmod(frame+r.fps*dt,LAST)
		seek(next)
		if guide_id!=r.current or next<last_playhead:
			guide_id=r.current
			guide.stop()
			var audio=r.clips[r.current].get("guide","")
			if not audio.is_empty():
				var stream=AudioStreamMP3.new()
				stream.data=Marshalls.base64_to_raw(audio)
				guide.stream=stream
				var pos=next/r.fps
				if pos<stream.get_length(): guide.play(pos)
		last_playhead=next
	elif guide_id!="":
		guide.stop()
		guide_id=""

func rect(box,color,radius=0):
	if not radius:
		draw_rect(box,color)
		return
	var style=StyleBoxFlat.new()
	style.bg_color=color
	style.set_corner_radius_all(radius)
	draw_style_box(style,box)

func label_at(x,y,title,c=Chrome.TEXT,fs=13,width=-1):
	draw_string(font,Vector2(x,y),title,HORIZONTAL_ALIGNMENT_LEFT,width,fs,c)

func _draw():
	var title=session.path.get_file() if not session.path.is_empty() else "未命名"
	title=("● " if dirty else "")+title+"  ·  Anchor"
	if get_window().title!=title: get_window().title=title
	chrome.draw()
	timeline.queue_redraw()

func show_help():
	Welcome.show(self)

func timeline_x(t):
	return timeline.px(t)

func toggle_handles():
	if not stage.handles.available(stage):
		refresh("请先选择未锁定且只有零个或一个锚点的图层")
		return
	playing=false
	var show=not stage.handles.visible
	set_tool(0)
	stage.handles.visible=show
	refresh("拖橙圈旋转，拖蓝块缩放，Ctrl 吸附，Esc 取消，R 退出" if show else "已关闭变换手柄")

func set_tool(i):
	stage.handles.visible=false
	tool=i
	panels.stale=true
	stage.pins=true
	refresh(["拖动锚点摆姿势，拖动未绑定图片可移动图层","选中图层后点击图片加点，点击已有点可共享锚点","点击锚点切换绝对锁定状态"][tool])

func toggle_auto():
	auto_key=not auto_key
	queue_redraw()

func toggle_mesh():
	stage.mesh=not stage.mesh
	stage.queue_redraw()
	queue_redraw()

func toggle_wind():
	remember()
	var l=r.layers[stage.selected]
	l.wind=not l.get("wind",false)
	refresh("风力随时间轴循环，越靠近锚点飘动越小")

func toggle_pins():
	stage.pins=not stage.pins
	stage.queue_redraw()
	queue_redraw()

func manual_key():
	remember()
	record()

func delete_key():
	timeline.remove_keys()

func move_layer(dir):
	var i=stage.selected
	if i<0: return
	reorder_layer(i,i+dir,r.layers[i].get("group",""))

func reorder_layer(i,j,group):
	if exporting or dialog_open or i<0 or i>=r.layers.size() or j<0 or j>=r.layers.size(): return
	if i==j and group==r.layers[i].get("group",""): return
	if r.layers[i].get("locked",false):
		refresh("请先解锁图层")
		return
	remember()
	timeline.reset()
	r.layers[i].group=group
	r.layers.insert(j,r.layers.pop_at(i))
	for s in r.poses(): s.v.insert(j,s.v.pop_at(i))
	select(j)
	refresh()

func remove_layer():
	var i=stage.selected
	if i<0 or r.layers[i].get('locked',false): return
	remember()
	timeline.reset()
	var linked=r.layers[i].ids.duplicate()
	r.layers.remove_at(i)
	for s in r.poses(): s.v.remove_at(i)
	Bindings.prune_hinges(r,linked)
	linked.sort()
	linked.reverse()
	for k in linked:
		if Bindings.owners(r,k).is_empty(): drop_point(k)
	select(mini(i,r.layers.size()-1))
	refresh()

const Bindings=preload("res://bindings.gd")

func edit_binding(split):
	var i=stage.selected
	var id=stage.active
	if id<0 or i<0 or id not in r.layers[i].ids: return
	if r.layers[i].get("locked",false):
		refresh("请先解锁图层")
		return
	if Bindings.owners(r,id).size()<2: return
	remember()
	timeline.reset()
	stage.multi.clear()
	if split:
		stage.active=Bindings.split(r,i,id)
		refresh("已拆分为独立点，保留各个片段的姿势和位置轨道")
	else:
		Bindings.unbind(r,r.layers[i],id)
		Bindings.prune_hinges(r,[id])
		stage.active=-1
		refresh("已解除本层绑定，其他图层仍然相连")

func drop_point(k):
	timeline.reset()
	stage.multi.clear()
	for layer in r.layers: Bindings.unbind(r,layer,k)
	r.points.remove_at(k)
	for a in r.points:
		if a.get("parent",-1)==k: a.erase("parent")
		elif a.get("parent",-1)>k: a.parent-=1
		if not a.has("hinge"): continue
		if k==a.hinge[0] or k==a.hinge[1]: a.erase("hinge")
		else:
			for i in 2:
				if a.hinge[i]>k: a.hinge[i]-=1
	for s in r.poses(): s.p.remove_at(k)
	for l in r.layers:
		for i in l.ids.size():
			if l.ids[i]>k: l.ids[i]-=1

func remove_point():
	if stage.active<0 or locked_point(stage.active): return
	if Bindings.owners(r,stage.active).size()>1:
		dialog_open=true
		playing=false
		var d=ConfirmationDialog.new()
		d.title="删除共享锚点"
		d.dialog_text="将从 %d 个图层中删除此锚点及其位置轨道。\n只想断开当前层时，请取消后点「仅解除本层」。"%Bindings.owners(r,stage.active).size()
		d.ok_button_text="从所有层删除"
		d.cancel_button_text="取消"
		add_child(d)
		d.canceled.connect(close_dialog.bind(d))
		d.confirmed.connect(func():
			close_dialog(d)
			delete_selected_pin())
		d.popup_centered()
		return
	delete_selected_pin()

func delete_selected_pin():
	remember()
	drop_point(stage.active)
	stage.active=-1
	refresh()

func visibility(i):
	remember()
	r.layers[i].visible=not r.layers[i].visible
	refresh()

func set_soft(val):
	remember()
	r.layers[stage.selected].soft=val
	refresh()

func adjust(factor,deg):
	remember()
	var l=r.layers[stage.selected]
	var c=l.origin+l.size*0.5
	l.size*=factor
	l.origin=c-l.size*0.5
	l.angle=l.get("angle",0.0)+deg_to_rad(deg)
	refresh("已调整未绑定图层，按 A 添加锚点")

func set_mode(i):
	remember()
	r.mode=i
	refresh()

const Variants=preload("res://variants.gd")
var replace_slot=-1

func variant_library():
	if stage.selected<0: return
	if r.layers[stage.selected].get("locked",false):
		refresh("请先解锁图层")
		return
	playing=false
	dialog_open=true
	var d=preload("res://variant_dialog.gd").new()
	add_child(d)
	d.init(self)
	d.popup_centered(Vector2i(545,440))

func apply_variant(slot):
	if stage.selected<0: return
	var l=r.layers[stage.selected]
	if slot<0 or slot>=l.assets.size() or l.variant==slot: return
	remember()
	l.variant=slot
	if auto_key and animating: record_property("variant")
	refresh("已切换至 "+Variants.label(l,slot))

func cycle():
	var l=r.layers[stage.selected]
	if l.assets.size()<2:
		refresh("先添加第二张贴图，示例鞋子可直接换色")
		return
	apply_variant((l.variant+1)%l.assets.size())

func fix(i):
	var a=r.points[i]
	pin_option(i,"fixed" if a.fixed else "locked")

func pin_option(i,flag):
	var a=r.points[i]
	playing=false
	stage.multi.clear()
	remember()
	stage.active=i
	a[flag]=not a.get(flag,flag=="follow")
	refresh({"locked":"绝对锁定","block":"反向阻断","follow":"相对跟随","fixed":"旧版固定"}[flag]+("已开启" if a[flag] else "已关闭"))

func set_parent_pin(index,options,id):
	var parent=options[index]
	var a=r.points[id]
	if a.get("parent",-1)==parent or not r.can_parent(id,parent): return
	playing=false
	remember()
	if parent<0: a.erase("parent")
	else: a.parent=parent
	refresh("已解除上游关系" if parent<0 else "已设置上游，保留当前相对位置")

func relative_offset(text,id,axis):
	var a=r.points[id]
	if a.get("locked",false) or a.fixed or locked_point(id) or not a.has("parent"): return
	playing=false
	remember()
	var target=a.p
	target[axis]=r.points[a.parent].p[axis]+text.to_float()
	r.solve(id,target)
	if auto_key and animating:
		channel="p"
		record()
	else: refresh()

func add_pin(p,id):
	var i=stage.selected
	if i<0: return
	var l=r.layers[i]
	if l.get("locked",false): return
	if id in l.ids:
		stage.active=id
		refresh("该点已绑定在当前图层")
		return
	if l.ids.size()==1 and has_pose_transform(l):
		refresh("此层已有旋转或缩放动画。请先清除对应轨道，或保留单锚点")
		return
	if id>=0: p=r.points[id].p
	var local=stage.local_at(i,p)
	if local==null:
		refresh("请点击所选图片范围内的位置或重叠锚点")
		return
	remember()
	if id<0: id=r.point(p)
	if l.ids.size()==1 and l.get("magnify",1.0)!=1.0:
		var mag=l.magnify
		l.size*=mag
		l.local[0]*=mag
		local*=mag
		l.magnify=1.0
		l.base_magnify=1.0
	l.ids.append(id)
	l.local.append(local)
	stage.active=id
	fit_keys()
	refresh("已绑定锚点 %02d，可选择另一图层并点击此点共享"%(id+1))

func _gui_input(e):
	if dialog_open or exporting: return
	if e is InputEventMouseButton and e.pressed:
		timeline.detach()
		if get_viewport().gui_get_focus_owner(): get_viewport().gui_release_focus()
	if not (e is InputEventMouseMotion or e is InputEventMouseButton): return
	var m=e.position
	var p=stage.world(m-stage.position)
	if dragging=="handle":
		if e is InputEventMouseMotion:
			stage.handles.preview(stage,p,e.ctrl_pressed)
			message="旋转 %.1f°"%stage.handles.current if stage.handles.prop=="turn" else "缩放 %.1f%%"%(stage.handles.current*100)
			queue_redraw()
		elif e.button_index==MOUSE_BUTTON_LEFT and not e.pressed:
			dragging=""
			stage.handles.finish(self,true)
		return
	if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT and e.pressed and stage.get_rect().has_point(m) and stage.handles.begin(stage,p):
		playing=false
		dragging="handle"
		return
	if snap: p=p.snapped(Vector2(8,8))
	if e is InputEventMouseMotion:
		if dragging=="":
			chrome.mouse=m
			queue_redraw()
		if dragging in ["pin","multi","image"] and not drag_started:
			if m.distance_to(down_at)<2: return
			remember()
			if dragging=="image" and animating:
				var l=r.layers[stage.selected]
				stage.active=add_pivot(l)
				grab_offset=r.points[stage.active].p-last_pos
				dragging="pin"
				channel="p"
			drag_started=true
		match dragging:
			"box":
				stage.box.end=p
				stage.queue_redraw()
			"multi":
				var delta=p-last_pos
				var targets={}
				for k in stage.multi: targets[k]=r.points[k].p+delta
				r.place(targets)
				r.solve(-1,Vector2.ZERO)
				if auto_key and animating:
					channel="pose"
					record()
				else: refresh()
			"paint": paint_at(p)
			"pan":
				auto_fit=false
				stage.pan+=e.relative
				stage.queue_redraw()
			"pin":
				r.solve(stage.active,p+grab_offset)
				if auto_key and animating:
					if channel!="p": channel="pose"
					record()
				else: refresh()
			"image":
				r.layers[stage.selected].origin+=p-last_pos
				refresh()
		last_pos=p
		return
	if not e is InputEventMouseButton: return
	if not e.pressed:
		if dragging in ["pin","multi"] and drag_started: panels.stale=true
		if dragging=="box":
			for k in r.points.size():
				if stage.box.abs().has_point(r.points[k].p) and not r.points[k].fixed and not r.points[k].get("locked",false) and not locked_point(k): stage.multi.append(k)
			stage.box=Rect2()
			refresh("框选了 %d 个可动点，拖动其中任意点一起移动"%stage.multi.size())
		dragging=""
		return
	if e.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		var dir=1 if e.button_index==MOUSE_BUTTON_WHEEL_UP else -1
		if stage.get_rect().has_point(m):
			auto_fit=false
			stage.zoom=clampf(stage.zoom*pow(1.15,dir),0.08,8)
			stage.pan=m-stage.position-stage.size*0.5-p*stage.zoom
			stage.queue_redraw()
		queue_redraw()
		return
	if e.button_index==MOUSE_BUTTON_LEFT:
		var action=chrome.hit(m)
		if not action.is_empty():
			if action.enabled: action["call"].call()
			queue_redraw()
			return
	if not stage.get_rect().has_point(m): return
	last_pos=p
	down_at=m
	drag_started=false
	grab_offset=Vector2.ZERO
	if e.button_index==MOUSE_BUTTON_LEFT and e.shift_pressed and tool==0:
		playing=false
		dragging="box"
		stage.box=Rect2(p,Vector2.ZERO)
		stage.multi.clear()
		return
	if e.button_index==MOUSE_BUTTON_MIDDLE:
		dragging="pan"
		return
	if tool>=3:
		playing=false
		edit_mesh(p,e.button_index==MOUSE_BUTTON_RIGHT)
		return
	var id=stage.nearest(p) if stage.pins else -1
	if id not in stage.multi: stage.multi.clear()
	if e.button_index==MOUSE_BUTTON_RIGHT or tool==2:
		if id>=0: fix(id)
		return
	if e.button_index!=MOUSE_BUTTON_LEFT: return
	playing=false
	frame=round(frame)
	if tool==1:
		add_pin(p,id)
	elif id>=0:
		stage.active=id
		if not r.points[id].fixed and not r.points[id].get("locked",false) and not locked_point(id):
			dragging="multi" if stage.multi.size()>1 else "pin"
		refresh("右键解除锁定" if r.points[id].fixed or r.points[id].get("locked",false) else "拖动锚点，按 K 记录姿势")
	else:
		for i in range(r.layers.size()-1,-1,-1):
			var l=r.layers[i]
			if not l.visible or l.get('locked',false): continue
			var local=stage.local_at(i,p)
			if local==null: continue
			if not preload("res://artwork.gd").hit(l,local): continue
			select(i)
			if l.ids.is_empty():
				dragging="image"
			else:
				var closest=l.ids[0]
				for k in l.ids:
					if p.distance_to(r.points[k].p)<p.distance_to(r.points[closest].p): closest=k
				if not r.points[closest].fixed and not r.points[closest].get("locked",false) and not locked_point(closest):
					stage.active=closest
					dragging="pin"
					grab_offset=r.points[closest].p-p
			return

var grab_offset=Vector2.ZERO
func _input(e):
	if not e is InputEventKey or not e.pressed or e.echo or exporting or dialog_open or dragging!="": return
	if get_viewport().gui_get_focus_owner() is LineEdit:
		if get_viewport().gui_get_focus_owner()==panels.search and e.keycode==KEY_ESCAPE:
			panels.search.clear()
			panels.search.release_focus()
			panels.stale=true
			get_viewport().set_input_as_handled()
		return
	if e.keycode==KEY_TAB and not e.ctrl_pressed:
		get_viewport().set_input_as_handled()
		focus_mode()

func _unhandled_key_input(e):
	if get_viewport().gui_get_focus_owner() is LineEdit: return
	if e is InputEventKey and e.pressed and e.keycode==KEY_ESCAPE and dragging=="handle":
		dragging=""
		stage.handles.finish(self,false)
		return
	if not e is InputEventKey or dialog_open or exporting or dragging!="" or not e.pressed or e.echo: return
	if e.ctrl_pressed:
		match e.keycode:
			KEY_C: copy_key()
			KEY_V: paste_key()
			KEY_D: duplicate_layer()
			KEY_Z: back(history,future)
			KEY_Y: back(future,history)
			KEY_S: save_project(e.shift_pressed)
			KEY_N: new_project()
			KEY_E: browse("sequence")
			KEY_P: command_palette()
			KEY_F: find_layer()
			KEY_O: browse("open")
		return
	match e.keycode:
		KEY_F1: show_help()
		KEY_SPACE: toggle_play()
		KEY_K: timeline.insert_key()
		KEY_A: set_tool(1)
		KEY_V: set_tool(0)
		KEY_F: set_tool(2)
		KEY_M: toggle_mesh()
		KEY_R: toggle_handles()
		KEY_LEFT: seek(round(frame)-1)
		KEY_RIGHT: seek(round(frame)+1)
		KEY_DELETE:
			if e.shift_pressed and r.clips[r.current].has("guide"):
				remember()
				r.clips[r.current].erase("guide")
				refresh("已删除参考音频")
			elif timeline.focused: timeline.remove_keys()
			elif stage.active>=0: remove_point()

func import_files(paths):
	if exporting or dialog_open or dragging!="": return
	if paths.size()==1 and paths[0].to_lower().ends_with(".anchor.json"):
		request_open(paths[0])
		return
	var count=0
	var notices=[]
	for path in paths:
		if path.get_extension().to_lower()=="psd":
			var n=import_psd(path,notices)
			count+=n
			continue
		if path.get_extension().to_lower() not in ["png","jpg","jpeg","webp"]: continue
		var img=Image.load_from_file(path)
		if img==null or img.is_empty(): continue
		if count==0: remember()
		var dims=Vector2(img.get_size())
		dims*=minf(1,400/maxf(dims.x,dims.y))
		var l=r.layer(path.get_file().get_basename(),img,-dims*0.5-stage.pan/stage.zoom,[],true)
		l.size=dims
		count+=1
	if count:
		fit_keys()
		select(r.layers.size()-1)
		tool=0
		refresh("已导入 %d 层，先拖动摆放，再按 A 放置锚点"%count)
	else: refresh("没有可读取的 PNG、JPG、WebP 或 PSD 图片")
	if not notices.is_empty(): refresh(" · ".join(notices))

func browse(kind):
	playing=false
	dialog_open=true
	var d=FileDialog.new()
	add_child(d)
	d.access=FileDialog.ACCESS_FILESYSTEM
	d.file_mode={"audio":FileDialog.FILE_MODE_OPEN_FILE,"save":FileDialog.FILE_MODE_SAVE_FILE,"open":FileDialog.FILE_MODE_OPEN_FILE,"import":FileDialog.FILE_MODE_OPEN_FILES,"replace":FileDialog.FILE_MODE_OPEN_FILE,"variant":FileDialog.FILE_MODE_OPEN_FILE,"sequence":FileDialog.FILE_MODE_OPEN_DIR}[kind]
	if kind in ["save","open"]:
		d.filters=PackedStringArray(["*.json ; Anchor"])
		if kind=="save":
			if session.path!="": d.current_path=ProjectSettings.globalize_path(session.path)
			else: d.current_file="character.anchor.json"
	elif kind=="audio": d.filters=PackedStringArray(["*.mp3 ; MP3"])
	elif kind=="import": d.filters=PackedStringArray(["*.png,*.jpg,*.jpeg,*.webp,*.psd ; Images and PSD"])
	elif kind!="sequence": d.filters=PackedStringArray(["*.png,*.jpg,*.jpeg,*.webp ; Images"])
	d.title={"audio":"选择片段参考音频（MP3）","save":"保存工程","open":"打开工程","import":"导入图层","replace":"替换此贴图的全部引用","variant":"添加贴图","sequence":"选择序列输出目录"}[kind]
	d.canceled.connect(func():
		save_next=Callable()
		close_dialog(d))
	d.files_selected.connect(func(paths):
		close_dialog(d)
		import_files(paths))
	if kind not in ["import","sequence"]:
		d.file_selected.connect(func(path):
			close_dialog(d)
			if kind=="open": request_open(path)
			else: file_action(kind,path))
	d.dir_selected.connect(func(path):
		close_dialog(d)
		export_frames(path))
	d.popup_centered_ratio(0.7)

func close_dialog(d):
	d.hide()
	d.queue_free()
	dialog_open=false

func file_action(kind,path):
	if kind=="audio":
		var sound=AudioStreamMP3.load_from_file(path)
		if not sound or sound.get_length()<=0:
			refresh("音频无法读取")
			return
		remember()
		r.clips[r.current].guide=Marshalls.raw_to_base64(sound.data)
		refresh("已嵌入参考音频 · 空格试听，Shift+Delete 移除，可随 MP4 导出")
	elif kind=="save":
		if not path.ends_with(".json"): path+=".anchor.json"
		r.cursor=frame
		var after=save_next
		save_next=Callable()
		if not session.save(r,path):
			refresh(session.error)
			return
		Welcome.add(path)
		refresh("已保存 "+path)
		if after.is_valid(): after.call_deferred()
	elif kind=="open":
		var next=Doc.decode(FileAccess.get_file_as_string(path))
		if next==null:
			refresh("无法读取此工程，当前内容已保留")
			return
		reset_doc(next,path)
	elif kind in ["variant","replace"] and stage.selected>=0:
		var img=Image.load_from_file(path)
		if img==null or img.is_empty():
			refresh("图片无法读取，原贴图已保留")
			return
		var l=r.layers[stage.selected]
		if kind=="replace" and (replace_slot<0 or replace_slot>=l.assets.size()): return
		if l.get("locked",false):
			refresh("请先解锁图层")
			return
		remember()
		Variants.ensure_labels(l)
		if kind=="replace":
			l.assets[replace_slot]=r.asset(img)
			refresh("已原位替换 "+Variants.label(l,replace_slot)+"，保留动画和绑定")
			replace_slot=-1
			return
		l.asset_names.append(path.get_file().get_basename())
		l.assets.append(r.asset(img))
		l.variant=l.assets.size()-1
		if auto_key and animating: record_property('variant')
		refresh("已添加贴图，按原图尺寸对齐")

func export_dialog():
	playing=false
	dialog_open=true
	var dialog=preload("res://export_dialog.gd").new()
	add_child(dialog)
	dialog.init(self)
	dialog.popup_centered(Vector2i(575,420))

func format_menu():
	var menu=PopupMenu.new()
	menu.name="OutputFormats"
	add_child(menu)
	var formats=["png","gif","webp","mp4","motion"]
	var labels=["PNG · 透明序列","GIF · 循环动图","WebP · 动图","MP4 · 视频","Motion · 独立动作包"]
	for i in formats.size():
		menu.add_radio_check_item(labels[i],i)
		menu.set_item_checked(i,output_format==formats[i])
	menu.id_pressed.connect(func(i):
		output_format=formats[i]
		queue_redraw())
	menu.popup_hide.connect(menu.queue_free)
	menu.position=Vector2i(get_screen_transform()*Vector2(size.x-194,39))
	menu.popup()

func export_frames(dir):
	if exporting: return
	playing=false
	exporting=true
	current_job=preload("res://render_job.gd").new(r,output_format,RenderSettings.get_for(r))
	var overlay=AcceptDialog.new()
	overlay.title="导出 "+output_format.to_upper()
	overlay.ok_button_text="停止导出"
	overlay.dialog_hide_on_ok=false
	add_child(overlay)
	overlay.confirmed.connect(cancel_export)
	overlay.canceled.connect(cancel_export)
	var box=VBoxContainer.new()
	overlay.add_child(box)
	var label=Label.new()
	box.add_child(label)
	var bar=ProgressBar.new()
	bar.max_value=1
	bar.step=0.001
	box.add_child(bar)
	current_job.progress.connect(func(content,fraction):
		label.text=content
		bar.value=fraction)
	overlay.popup_centered(Vector2i(424,146))
	var success=await current_job.run(self,dir)
	last_folder=current_job.folder
	var result=""
	if current_job.cancelled:
		result="已停止导出，保留已写入的文件 "+last_folder
	elif success:
		result="已导出 %d 帧到 "%current_job.completed+current_job.path
	else:
		result=current_job.problem+" "+last_folder
	overlay.hide()
	overlay.queue_free()
	exporting=false
	current_job=null
	refresh(result)

func cancel_export():
	if current_job: current_job.cancel()

func _exit_tree():
	if use_preferences: Workspace.save_layout(self)

func _notification(what):
	if what in [NOTIFICATION_WM_CLOSE_REQUEST,NOTIFICATION_APPLICATION_FOCUS_OUT] and dragging=="handle":
		dragging=""
		stage.handles.finish(self,false)
	if what==NOTIFICATION_WM_CLOSE_REQUEST:
		if exporting: return
		if not dialog_open: confirm_change(func(): get_tree().quit())

func test():
	await get_tree().process_frame
	var result=preload("res://checks.gd").run(self)
	print("ANCHOR TEST ",result)
	get_tree().quit(0 if result else 1)

func layer_value(key,value,i):
	stage.multi.clear()
	remember()
	r.layers[i][key]=value
	refresh()

func change_opacity(t):
	if t.is_valid_float():
		layer_value("opacity",clampf(t.to_float()/100,0,1),stage.selected)
		if auto_key and animating: record_property("opacity")

func focus_point(id):
	stage.pins=true
	stage.active=id
	refresh()

func locked_point(id):
	return r.layers.any(func(l): return l.get("locked",false) and id in l.ids)

func toggle_snap():
	snap=not snap
	queue_redraw()

func cycle_bg():
	stage.bg=(stage.bg+1)%3
	stage.queue_redraw()

func edit_name(key="title"):
	if key!="point" and stage.selected<0: return
	var obj=r.points[stage.active] if key=="point" else r.layers[stage.selected]
	var prop="title" if key=="point" else key
	form("图层组 · 留空移出组" if key=="group" else "重命名",{"名称":obj.get(prop,"")},func(v):
		if prop=="title" and v[0].strip_edges()=="": return
		remember()
		obj[prop]=v[0].strip_edges()
		refresh())

func form(title,values,fn):
	playing=false
	dialog_open=true
	var d=ConfirmationDialog.new()
	d.title=title
	d.ok_button_text="确认"
	d.cancel_button_text="取消"
	add_child(d)
	var body=GridContainer.new()
	body.columns=2
	body.add_theme_constant_override("v_separation",10)
	d.add_child(body)
	var inputs=[]
	for key in values:
		var lbl=Label.new()
		lbl.text=key+"   "
		body.add_child(lbl)
		var input=LineEdit.new()
		input.custom_minimum_size.x=235
		input.text=str(values[key])
		body.add_child(input)
		inputs.append(input)
	d.confirmed.connect(func():
		var result=inputs.map(func(it): return it.text)
		close_dialog(d)
		fn.call(result))
	d.canceled.connect(close_dialog.bind(d))
	d.popup_centered(Vector2i(400,140))
	inputs.front().grab_focus()
	inputs.front().select_all()

func duplicate_layer():
	var i=stage.selected
	if i<0: return
	remember()
	timeline.reset()
	var l=r.layers[i].duplicate(true)
	l.title+=" 副本"
	l.locked=false
	l.origin+=Vector2(16,16)
	for j in l.ids.size():
		var k=l.ids[j]
		var a=r.points[k].duplicate(true)
		if a.has("parent"):
			var local=r.layers[i].ids.find(a.parent)
			if local<0: a.erase("parent")
			else: a.parent=r.points.size()-j+local
		a.p+=Vector2(16,16)
		map_track(a,func(pos): return pos+Vector2(16,16))
		if a.has("rail"): a.rail+=Vector2(16,16)
		a.erase("hinge")
		l.ids[j]=r.points.size()
		r.points.append(a)
		for s in r.poses(): s.p.append(s.p[k]+Vector2(16,16))
	r.layers.insert(i+1,l)
	for s in r.poses(): s.v.insert(i+1,s.v[i])
	select(i+1)
	refresh()

func transform_dialog():
	form("变换当前图层及其连接的图层",{"水平位移":0,"垂直位移":0,"缩放 %":100,"旋转角度":0},func(v):
		if v.all(func(t): return t.is_valid_float()): transform_island(Vector2(v[0].to_float(),v[1].to_float()),clampf(v[2].to_float()/100,0.01,100),deg_to_rad(v[3].to_float())))

func transform_island(delta,factor,angle):
	var l=r.layers[stage.selected]
	var center=r.warp(l,l.size/2)
	var ids=l.ids.duplicate()
	var group=[stage.selected]
	for pass_i in r.layers.size():
		var before=group.size()
		for j in r.layers.size():
			var other=r.layers[j]
			if j in group or not other.ids.any(func(k): return k in ids): continue
			group.append(j)
			for k in other.ids:
				if k not in ids: ids.append(k)
		if before==group.size(): break
	if ids.any(func(k): return r.points[k].get("locked",false)):
		refresh("请先解除相连锚点的绝对锁定")
		return
	if group.any(func(j): return r.layers[j].get("locked",false)):
		refresh("请先解锁相连图层")
		return
	remember()
	var transform_pos=func(p): return center+delta+(p-center).rotated(angle)*factor
	for k in ids:
		if r.points[k].has("rail"):
			r.points[k].rail=transform_pos.call(r.points[k].rail)
			r.points[k].axis+=rad_to_deg(angle)
		map_track(r.points[k],transform_pos)
		r.points[k].p=transform_pos.call(r.points[k].p)
		for s in r.poses(): s.p[k]=transform_pos.call(s.p[k])
	for j in group:
		var obj=r.layers[j]
		obj.origin=transform_pos.call(obj.origin+obj.size/2)-obj.size*factor/2
		obj.angle=obj.get("angle",0.0)+angle
		obj.size*=factor
		for k in obj.local.size(): obj.local[k]*=factor
	refresh("已同步变换 %d 个图层和关联关键帧"%group.size())

func autosave():
	timer=0
	if not dirty: return
	if session.autosave(r): refresh("已自动保存恢复副本")
	else: refresh(session.error)

func recover():
	var entries=session.recovery_entries()
	for entry in entries:
		var recovered=session.read_recovery(entry.file)
		if recovered:
			reset_doc(recovered,"",true)
			return
	refresh("暂无可用的恢复副本")

func recovery_dialog():
	var entries=session.recovery_entries()
	if entries.is_empty():
		refresh("暂无自动恢复副本")
		return
	playing=false
	dialog_open=true
	var d=ConfirmationDialog.new()
	d.title="恢复副本 · 以未命名工程打开"
	d.ok_button_text="打开副本"
	d.cancel_button_text="取消"
	add_child(d)
	var list=ItemList.new()
	d.add_child(list)
	for entry in entries:
		var local_time=entry.time+Time.get_time_zone_from_system().bias*60
		var label=Time.get_datetime_string_from_unix_time(int(local_time),true)
		list.add_item(label+"    "+str(entry.source))
	list.select(0)
	d.canceled.connect(close_dialog.bind(d))
	d.confirmed.connect(func():
		var selected=list.get_selected_items()
		close_dialog(d)
		if selected.is_empty(): return
		var recovered=session.read_recovery(entries[selected[0]].file)
		if not recovered:
			refresh("此副本无法读取，原工程已保留")
			return
		confirm_change(func(): reset_doc(recovered,"",true)))
	d.popup_centered(Vector2i(520,360))

func save_project(save_as=false):
	playing=false
	if save_as or session.path.is_empty():
		browse("save")
	else:
		file_action("save",session.path)

func request_open(path):
	var next=Doc.decode(FileAccess.get_file_as_string(path))
	if not next:
		refresh("无法读取此工程，当前内容已保留")
		return
	confirm_change(func(): reset_doc(next,path))

func confirm_change(action):
	if not dirty:
		action.call()
		return
	playing=false
	dialog_open=true
	var d=ConfirmationDialog.new()
	add_child(d)
	d.title="工程有未保存的更改"
	d.dialog_text="离开前要保存当前工程吗？"
	d.ok_button_text="保存并继续"
	d.cancel_button_text="返回编辑"
	d.add_button("放弃更改",true,"discard")
	d.canceled.connect(close_dialog.bind(d))
	d.custom_action.connect(func(code):
		if code=="discard":
			close_dialog(d)
			action.call_deferred())
	d.confirmed.connect(func():
		close_dialog(d)
		save_next=action
		save_project.call_deferred())
	d.popup_centered(Vector2i(440,155))

func joint_dialog():
	var i=stage.active
	var a=r.points[i]
	var ns=r.neighbors(i)
	var h=a.get("hinge",[ns[0] if ns.size()>0 else -1,ns[1] if ns.size()>1 else -1,-180,180])
	form("锚点 %d · 直线为 0°，顺时针为正"%(i+1),{
		"起点编号":h[0]+1,"终点编号":h[1]+1,"最小角 °":h[2],"最大角 °":h[3],
		"质量 0.01–100":a.get("mass",1),"影响权重 0.01–100":a.get("influence",1),
		"滑轨角度 °（留空禁用）":a.get("axis","")},func(v):
			if not v.slice(0,6).all(func(t): return t.is_valid_float()) or (v[6]!="" and not v[6].is_valid_float()):
				refresh("参数需为数字")
				return
			var start=v[0].to_int()-1
			var end=v[1].to_int()-1
			var lo=clampf(v[2].to_float(),-180,180)
			var hi=clampf(v[3].to_float(),-180,180)
			var limited=lo>-180 or hi<180
			if limited and (start not in ns or end not in ns or start==end or lo>hi):
				refresh("请指定两个不同的相邻锚点，编号可选 "+str(ns.map(func(k):return k+1)))
				return
			remember()
			a.mass=clampf(v[4].to_float(),0.01,100)
			a.influence=clampf(v[5].to_float(),0.01,100)
			if limited: a.hinge=[start,end,lo,hi]
			else: a.erase("hinge")
			if v[6]!="":
				a.axis=v[6].to_float()
				a.rail=a.p
			else:
				a.erase("axis")
				a.erase("rail")
			r.solve(-1,Vector2.ZERO)
			if auto_key and animating: record()
			refresh("已应用关节约束"))
var brush=32.0
var mirror=false
var paint_strength=0.0

func mirror_toggle():
	mirror=not mirror

func mesh_dialog():
	form("重新生成会重置顶点和权重",{"网格分段 3–48":16,"透明区域减密 1/0":1,"笔刷半径 px":brush},func(v):
		if not v.all(func(t): return t.is_valid_float()): return
		brush=clampf(v[2].to_float(),2,500)
		create_mesh(clampi(v[0].to_int(),3,48),v[1]=="1"))

func create_mesh(n,alpha):
	var l=r.layers[stage.selected]
	if l.get("locked",false): return
	remember()
	l.soft=true
	r.MeshTools.generate(l,n,alpha)
	stage.mesh=true
	refresh("生成 %d 个顶点 · 红色刚性，紫色柔性"%l.coords.size())

func mesh_tool(i):
	stage.handles.visible=false
	if not r.layers[stage.selected].has("coords"): create_mesh(16,true)
	tool=i
	stage.mesh=true
	refresh("左键添加、右键移除顶点，V 返回" if i==3 else "左键涂刚性、右键恢复柔性，V 返回")

func smooth_weights():
	remember()
	r.MeshTools.smooth(r.layers[stage.selected])
	refresh()

func edit_mesh(p,right):
	var i=stage.selected
	if i<0: return
	var l=r.layers[i]
	if l.get("locked",false) or not l.has("coords"): return
	if tool==4:
		remember()
		dragging="paint"
		paint_strength=1.0 if right else 0.0
		paint_at(p)
		return
	if right:
		var nearest=-1
		var dist=14/stage.zoom
		for j in range(4,l.coords.size()):
			var d=p.distance_to(stage.geo[i][j])
			if d<dist:
				nearest=j
				dist=d
		if nearest<0: return
		remember()
		l.coords.remove_at(nearest)
		l.weights.remove_at(nearest)
	else:
		var local=stage.local_at(i,p)
		if local==null or l.coords.size()>=5000: return
		var u=local/l.size
		if l.coords.any(func(t): return t.distance_to(u)<0.001): return
		remember()
		l.coords.append(u)
		l.weights.append(1.0)
	r.MeshTools.triangulate(l)
	refresh()

func paint_at(p):
	var i=stage.selected
	r.MeshTools.paint(r.layers[i],stage.geo[i],p,brush/stage.zoom,paint_strength,mirror)
	refresh()
func map_track(a,fn):
	for tracks in a.get("tracks",{}).values():
		for k in tracks.get("p",[]): k.value=fn.call(k.value)

func subject() -> Variant:
	if channel=="p" and stage.active>=0: return r.points[stage.active]
	if channel in r.Motion.LAYER_PROPERTIES and stage.selected>=0:
		var l=r.layers[stage.selected]
		if channel in ["turn","magnify"] and l.ids.size()>1: return null
		return l
	return null

func key_times():
	var obj=subject()
	if obj==null: return r.keys.keys()
	return r.Motion.track(obj,r.current,channel).map(func(k): return k.t)

func record_property(prop):
	channel=prop
	record()

func current_curve():
	var item=timeline.active()
	if item.prop in ["variant","event"]: return "step"
	var k=timeline.Tracks.entry(r,item,int(round(frame)))
	return k.curve if k!=null else curve

func curve_name():
	var current=current_curve()
	if current is Array: return "贝塞尔曲线"
	return "曲线 · 线性" if current=="linear" else "曲线 · 阶跃"

func edit_curve():
	var marks=timeline.selections.duplicate()
	if marks.is_empty(): marks=[{"lane":timeline.active(),"t":int(round(frame))}]
	marks=marks.filter(func(m): return m.lane.prop not in ["event","variant"])
	if marks.is_empty():
		refresh("贴图和事件为瞬时切换，不参与连续插值")
		return
	var batch=timeline.Tracks.gather(r,marks)
	playing=false
	dialog_open=true
	var d=ConfirmationDialog.new()
	d.title="出段曲线 · "+("新关键帧的默认插值" if batch.is_empty() else "%d 个关键帧"%batch.size())
	d.ok_button_text="应用"
	d.cancel_button_text="取消"
	add_child(d)
	var graph=preload("res://curve_editor.gd").new()
	graph.name="CurveGraph"
	graph.initialize(batch.front().key.curve if not batch.is_empty() else curve,font)
	d.add_child(graph)
	d.canceled.connect(close_dialog.bind(d))
	d.confirmed.connect(func():
		close_dialog(d)
		curve=graph.curve
		if batch.is_empty():
			refresh("已设置新关键帧的默认插值")
			return
		remember()
		for mark in batch:
			mark.key.curve=curve
			timeline.Tracks.insert(r,mark.lane,mark.key,mark.key.t)
		seek(frame)
		refresh("已更新 %d 处出段曲线"%batch.size()))
	d.popup_centered(Vector2i(590,465))

func copy_key():
	timeline.copy_keys()

func paste_key():
	timeline.paste_keys()

const Clips=preload("res://clips.gd")

func switch_clip(title,t=0):
	playing=false
	guide.stop()
	guide_id=""
	r.current=title
	timeline.reset()
	channel="pose"
	animating=true
	seek(t)

func clip_menu(creating=false):
	playing=false
	var menu=PopupMenu.new()
	menu.name="ClipMenu"
	add_child(menu)
	var titles=r.clips.keys()
	if not creating:
		for i in titles.size():
			menu.add_radio_check_item(titles[i],i)
			menu.set_item_checked(i,titles[i]==r.current)
		menu.add_separator()
	var n=titles.size()
	menu.add_item("新建空白片段",n)
	menu.add_item("复制当前片段",n+1)
	if not creating:
		menu.add_item("重命名当前片段",n+2)
		menu.add_item("等比变速…",n+3)
		menu.add_item("删除当前片段…",n+4)
		menu.set_item_disabled(menu.item_count-1,n==1)
	menu.id_pressed.connect(func(index):
		if index<n: switch_clip(titles[index])
		else: manage_clip.call_deferred(index-n))
	menu.popup_hide.connect(menu.queue_free)
	var loc=get_screen_transform()*Vector2(407 if creating else 284,size.y-timeline_height+34)
	menu.position=Vector2i(loc)
	menu.popup()

func new_clip():
	clip_menu(true)

func manage_clip(index):
	if index==3:
		clip_settings(true)
		return
	if index==4:
		if r.clips.size()<2: return
		var d=ConfirmationDialog.new()
		d.title="删除片段"
		d.dialog_text="删除「"+r.current+"」及其所有关键帧、事件和参考音频？"
		d.ok_button_text="删除"
		d.cancel_button_text="取消"
		dialog_open=true
		add_child(d)
		d.canceled.connect(close_dialog.bind(d))
		d.confirmed.connect(func():
			close_dialog(d)
			remember()
			Clips.remove(r)
			switch_clip(r.current)
			refresh("已删除片段，可用 Ctrl+Z 撤销"))
		d.popup_centered()
		return
	var initial=r.current if index==2 else Clips.suggested(r)
	form(["从基础姿势新建片段","复制当前片段","重命名片段"][index],{"片段名":initial},func(v):
		var title=v[0].strip_edges()
		if index==2 and title==r.current: return
		var error=Clips.name_error(r,title)
		if error!="":
			refresh(error)
			return
		remember()
		if index==2: Clips.rename(r,title)
		else: Clips.create(r,title,index==1)
		switch_clip(title,frame if index==2 else 0)
		refresh("当前片段 · "+title))

func next_clip():
	var titles=r.clips.keys()
	switch_clip(titles[(titles.find(r.current)+1)%titles.size()])

func clip_settings(scale_keys=false):
	var title="等比缩放关键帧与事件" if scale_keys else "修改时长 · 保持关键帧位置"
	if r.clips[r.current].has("guide"): title+="（音频保持原速）"
	form(title,{"结束帧":LAST,"帧率":r.fps},func(v):
		if not v.all(func(t):return t.is_valid_int()):
			refresh("帧数和帧率必须为整数")
			return
		retime(v[0].to_int(),v[1].to_int(),scale_keys))

func retime(length,fps,scale_keys):
	if r.duration==length and r.fps==fps: return
	var change=Clips.plan(r,length,fps,scale_keys)
	if change.has("error"):
		refresh(change.error)
		return
	var next=frame*length/float(r.duration) if scale_keys else frame
	remember()
	Clips.apply(r,change)
	switch_clip(r.current,next)
	refresh("已等比调整片段和导出范围" if scale_keys else "已调整时长与帧率")

func add_event():
	var events=r.clips[r.current].events
	var time=int(round(frame))
	var title=""
	for ev in events:
		if ev.t==time: title=ev.name
	form("事件 · 第 %d 帧"%time,{"名称（留空删除）":title},func(v):
		remember()
		for ev in events.duplicate():
			if ev.t==time: events.erase(ev)
		if not v[0].is_empty(): events.append({"t":time,"name":v[0]})
		refresh())

func toggle_onion():
	onion=not onion
	ghosts()
	queue_redraw()

func ghosts():
	stage.ghosts.clear()
	if not onion or playing or exporting: return
	var before=r.pose()
	for t in [frame-3,frame+3]:
		if t<0 or t>LAST: continue
		r.sample(t)
		for l in r.layers:
			if l.visible: stage.ghosts.append([r.triangles(l),r.geometry(l),r.uvs(l),l.assets[l.variant].tex])
	r.sample(frame)
	r.restore(before)
	stage.queue_redraw()
func add_effect(id):
	if stage.selected<0 or id not in r.Effects.types(): return
	remember()
	var l=r.layers[stage.selected]
	if not l.has("effects"): l.effects=[]
	l.effects.append(r.Effects.create(id))
	refresh("效果按从上到下顺序执行，点击效果名调整参数")

func effect_form(j):
	var fx=r.layers[stage.selected].effects[j]
	form(fx.id,{"强度 / 碰撞半径":fx.amount,"每片段周期数":fx.cycles,"弹簧阻尼":fx.damping,"碰撞中心 X":fx.x,"碰撞中心 Y":fx.y},func(v):
		if not v.all(func(t): return t.is_valid_float()): return
		remember()
		fx.amount=clampf(v[0].to_float(),-5000,5000)
		fx.cycles=clampi(v[1].to_int(),1,100)
		fx.damping=clampf(v[2].to_float(),0.01,5)
		fx.x=v[3].to_float()
		fx.y=v[4].to_float()
		refresh())

func effect_action(j,action):
	var stack=r.layers[stage.selected].effects
	remember()
	match action:
		"toggle": stack[j].enabled=not stack[j].enabled
		"up":
			if j>0: stack.insert(j-1,stack.pop_at(j))
		"remove": stack.remove_at(j)
	refresh()
func import_psd(path,notices):
	var python=ProjectSettings.globalize_path("res://.local/psd/Scripts/python.exe")
	if not FileAccess.file_exists(python):
		notices.append("请先运行 setup-psd.ps1 安装 PSD 依赖")
		return 0
	var output=[]
	var code=OS.execute(python,[ProjectSettings.globalize_path("res://tools/psd_layers.py"),ProjectSettings.globalize_path(path)],output)
	if code!=0 or output.is_empty():
		notices.append("PSD 读取失败，请检查是否含有可用的像素层")
		return 0
	var data=JSON.parse_string(output[0])
	if not data is Dictionary: return 0
	var dims=Vector2(data.size[0],data.size[1])
	var factor=minf(1.0,420.0/maxf(dims.x,dims.y))
	var count=0
	for item in data.layers:
		var img=Image.new()
		if img.load_png_from_buffer(Marshalls.base64_to_raw(item.png))!=OK: continue
		if count==0: remember()
		var pos=(Vector2(item.x,item.y)-dims/2)*factor-stage.pan/stage.zoom
		var l=r.layer(item.title,img,pos,[],true)
		l.size*=factor
		l.group=item.group
		l.visible=item.visible
		l.opacity=item.opacity
		count+=1
	if not data.warnings.is_empty(): notices.append("PSD 有 %d 项特殊层或蒙版未还原，请检查外观"%data.warnings.size())
	return count

func skin_dialog():
	form("将当前各层贴图保存为套装",{"套装名称":"套装 "+str(r.skin_names().size()+1)},func(v): save_skin(v[0].strip_edges()))

func save_skin(title):
	if title.is_empty(): return
	remember()
	for l in r.layers:
		if not l.has("skins"): l.skins={}
		l.skins[title]=l.variant
	refresh("已保存套装 "+title)

func apply_skin(title):
	remember()
	if auto_key and animating: ensure_record_base()
	var t=int(round(frame))
	for i in r.layers.size():
		var l=r.layers[i]
		if not l.get("skins",{}).has(title): continue
		var old=l.variant
		l.variant=l.skins[title]
		if auto_key and animating:
			var track=r.Motion.track(l,r.current,"variant",true)
			if t>0 and track.is_empty(): r.Motion.put(track,0,old,"step")
			r.Motion.put(track,t,l.variant,"step")
	channel="variant"
	refresh("已应用套装 "+title)
func compare():
	var vp=SubViewport.new()
	vp.size=Vector2i(1024,1024)
	vp.transparent_bg=true
	vp.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var player=preload("res://motion_player.gd").new()
	player.playing=false
	player.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	player.position=Vector2(512,512)
	player.scale=Vector2(2,2)
	vp.add_child(player)
	if not player.load_file("res://.local/demo.motion.json"):
		get_tree().quit(1)
		return
	player.seek(24)
	await RenderingServer.frame_post_draw
	var err=vp.get_texture().get_image().save_png("res://.local/godot.png")
	get_tree().quit(err)
func has_pose_transform(l):
	for tracks in l.get("tracks",{}).values():
		for prop in ["turn","magnify"]:
			if not tracks.get(prop,[]).is_empty(): return true
	return false

func add_pivot(l):
	var id=r.point(l.origin+l.size*0.5)
	l.ids.append(id)
	l.local.append(l.size*0.5)
	fit_keys()
	ensure_record_base()
	return id

func toggle_mode():
	timeline.detach()
	playing=false
	animating=not animating
	tool=0
	stage.pins=true
	refresh("动画模式 · 拖动未绑定图片会自动创建中心点" if animating else "摆放模式 · 拖动调整图片位置，按 A 绑定锚点")

func change_numeric(text,prop):
	if stage.selected<0 or not text.is_valid_float(): return
	var l=r.layers[stage.selected]
	if l.get("locked",false) or l.ids.size()>1: return
	var value=text.to_float()
	if prop=="magnify": value=clampf(value/100.0,0.01,100)
	remember()
	l[prop]=value
	channel=prop
	if auto_key and animating: record()
	else: refresh()
