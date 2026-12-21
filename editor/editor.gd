extends Control

const InputRouter=preload("res://editor/ui/input_router.gd")
const PinActions=preload("res://editor/rigging/pin_actions.gd")
const FileActions=preload("res://editor/project/file_actions.gd")
const ExportActions=preload("res://editor/export/export_actions.gd")
const MeshActions=preload("res://editor/rigging/mesh_actions.gd")
const ClipActions=preload("res://editor/animation/clip_actions.gd")
const Chains=preload("res://editor/rigging/chains.gd")
const LayerActions=preload("res://editor/rigging/layer_actions.gd")
const Appearance=preload("res://editor/rigging/appearance.gd")
const Welcome=preload("res://editor/ui/welcome.gd")
const Demo=preload("res://examples/demo.gd")
const OnionPreview=preload("res://editor/animation/onion_preview.gd")
const Rig=preload("res://addons/anchor/rigging/rig.gd")
const Doc=preload("res://addons/anchor/core/document.gd")
const Stage=preload("res://addons/anchor/rendering/stage.gd")
const Chrome=preload("res://editor/ui/chrome.gd")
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
var timeline=preload("res://editor/animation/timeline.gd").new()
const Workspace=preload("res://editor/ui/workspace.gd")
var timeline_pref=232
var timeline_height=232
var use_preferences=false
var onion=false
var ghost_count=1
var ghost_step=3
var show_path=false
var pose_book={}
var output_format="png"
var panels=preload("res://editor/ui/panels.gd").new()
var snap=false
var timer=0.0
var session=preload('res://editor/project/project_session.gd').new()
var save_next=Callable()
var drag_started=false
var down_at=Vector2.ZERO
var r=Demo.make()
var stage=Stage.new()
const Relations=preload("res://editor/ui/relations.gd")
var relations=Relations.new()
var indicators=Node2D.new()
var frame_checks=preload("res://editor/rigging/frame_checks.gd").new()
var refine=preload("res://editor/rigging/refine_tool.gd").new()
var reference=preload("res://editor/ui/reference.gd").new()
var font=SystemFont.new()
var recent_split={}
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
var auto_key=false
var recovery_time=""
var animating=true
var exporting=false
var show_camera=false
var last_folder=""
var current_job
const RenderSettings=preload("res://addons/anchor/rendering/render_settings.gd")

func _ready():
	font.font_names=["Microsoft YaHei UI","Microsoft YaHei","Noto Sans CJK SC","Segoe UI"]
	add_child(guide)
	stage.rig=r
	stage.mouse_filter=Control.MOUSE_FILTER_IGNORE
	stage.clip_contents=true
	add_child(stage)
	stage.add_child(reference)
	stage.draw.connect(reference.queue_redraw)
	stage.draw.connect(refine.draw.bind(self))
	stage.add_child(indicators)
	stage.draw.connect(indicators.queue_redraw)
	indicators.draw.connect(Relations.draw.bind(self))
	indicators.draw.connect(frame_checks.draw.bind(self))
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
	if "--ipc" in OS.get_cmdline_user_args():
		var bridge=preload("res://editor/automation/session.gd").new()
		bridge.start(self,OS.get_cmdline_user_args())
		if not bridge.is_inside_tree(): bridge.free()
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
		["save_as","批量导出与图集…",func(): preload("res://editor/export/batch_dialog.gd").new().show_for(self)],
		["copy","复制所选锚点及下属链",Chains.copy_dialog.bind(self,false)],
		["copy","镜像所选锚点及下属链",Chains.copy_dialog.bind(self,true)],
		["help","最近工程与帮助   F1",show_help]]

func command_palette():
	if dialog_open or exporting: return
	playing=false
	dialog_open=true
	var palette=preload("res://editor/ui/commands.gd").new()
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
	frame_checks.schedule()
	r.cursor=frame
	if msg!="": message=msg
	stage.rig=r
	stage.camera_frame=RenderSettings.bounds(RenderSettings.get_for(r)) if show_camera else Rect2()
	stage.refresh()
	queue_redraw()

func snapshot():
	return session.capture(r,frame,stage.selected,stage.active,animating,channel)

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
	stage.trajectory.clear()
	timeline.detach()
	session.restore_rig(r,s)
	animating=s.animating
	channel=s.channel
	frame=s.frame
	select(s.selected)
	stage.active=s.active
	refresh("已恢复编辑状态")

func reset_doc(next,file="",unsaved=false):
	frame_checks.reset()
	recent_split.clear()
	relations.picking=false
	playing=false
	timer=0
	session.reset(file,unsaved)
	reference.restore(file)
	stage.paint_channel="weights"
	auto_key=false
	recovery_time=""
	Welcome.add(file)
	panels.search.clear()
	panels.collapsed.clear()
	panels.tab=0
	panels.stale=true
	r=next
	animating=not r.keys.is_empty() or r.clips[r.current].has('rest') or not r.clips[r.current].get('order',[]).is_empty()
	channel='pose'
	stage.ghosts.clear()
	stage.trajectory.clear()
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
	if prev.points.size()!=r.points.size() or prev.layers.size()!=r.layers.size() or prev.current!=r.current:
		r.ensure_rest()
		return
	r.ensure_rest({"p":prev.points.map(func(a):return a.p),"v":prev.layers.map(func(l):return l.variant)})

func record():
	if channel=="order":
		LayerActions.key_order(self,r.draw_order())
		return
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
			var prior=previous.points if channel=="p" else previous.layers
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
	if panels.tree.order!=r.draw_order(): panels.stale=true
	refresh()
	ghosts()

func toggle_play():
	animating=true
	playing=not playing
	stage.ghosts.clear()
	stage.trajectory.clear()
	if playing and frame>=LAST: seek(0)
	if not playing: seek(round(frame))
	queue_redraw()

func _process(dt):
	frame_checks.update(self)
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

func pin_hint():
	if r.layers.is_empty(): return "先拖入图片或点击「导入图片」，再按 A 添加锚点"
	if stage.selected<0: return "请先在左侧选中一个图层"
	return "在所选图层上单击添加锚点"

func set_tool(i):
	relations.picking=false
	stage.handles.visible=false
	tool=i
	if i==1:
		panels.tab=0
		panels.folded_sections["锚点"]=false
		panels.scroller.scroll_vertical=0
	panels.stale=true
	stage.pins=true
	refresh(["拖动锚点摆姿势，拖动未绑定图片可移动图层",pin_hint(),"点击锚点切换绝对锁定状态"][tool])

func toggle_auto():
	auto_key=not (auto_key and animating)
	if auto_key:
		animating=true
		refresh("自动记录已开启 · 拖动将写入当前帧，Ctrl + Z 可撤销")
	else:
		refresh("手动记录 · 换帧或播放前按 K 记录")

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
	if channel!="order": remember()
	record()

func delete_key():
	timeline.remove_keys()

func move_layer(dir):
	LayerActions.move_layer(self,dir)

func reorder_layer(i,j,group):
	LayerActions.reorder_layer(self,i,j,group)

func remove_layer():
	LayerActions.remove_layer(self)

const Bindings=preload("res://editor/rigging/bindings.gd")

func edit_binding(split):
	PinActions.edit_binding(self,split)

func drop_point(k):
	PinActions.drop_point(self,k)

func remove_point():
	PinActions.remove_point(self)

func delete_selected_pin():
	PinActions.delete_selected_pin(self)

func visibility(i):
	LayerActions.visibility(self,i)

func set_soft(val):
	LayerActions.set_soft(self,val)

func adjust(factor,deg):
	LayerActions.adjust(self,factor,deg)

func set_mode(i):
	LayerActions.set_mode(self,i)

const Variants=preload("res://editor/rigging/variants.gd")
var replace_slot=-1

func variant_library():
	Appearance.variant_library(self)

func apply_variant(slot):
	Appearance.apply_variant(self,slot)

func cycle():
	Appearance.cycle(self)

func fix(i):
	PinActions.fix(self,i)

func pin_option(i,flag):
	PinActions.pin_option(self,i,flag)

func set_parent_pin(index,options,id):
	PinActions.set_parent_pin(self,index,options,id)

func relative_offset(text,id,axis):
	PinActions.relative_offset(self,text,id,axis)

func add_pin(p,id):
	PinActions.add_pin(self,p,id)

func _gui_input(e):
	InputRouter._gui_input(self,e)

var grab_offset=Vector2.ZERO
func _input(e):
	InputRouter._input(self,e)

func _unhandled_key_input(e):
	InputRouter._unhandled_key_input(self,e)

func import_files(paths):
	FileActions.import_files(self,paths)

func browse(kind):
	FileActions.browse(self,kind)

func close_dialog(d):
	d.hide()
	d.queue_free()
	dialog_open=false

func file_action(kind,path):
	FileActions.file_action(self,kind,path)

func export_dialog():
	ExportActions.export_dialog(self)

func format_menu():
	ExportActions.format_menu(self)

func export_frames(dir):
	await ExportActions.export_frames(self,dir)

func cancel_export():
	ExportActions.cancel_export(self)

func _exit_tree():
	if use_preferences: Workspace.save_layout(self)

func _notification(what):
	if what in [NOTIFICATION_WM_CLOSE_REQUEST,NOTIFICATION_APPLICATION_FOCUS_OUT] and dragging=="refine":
		refine.cancel(self)
	if what in [NOTIFICATION_WM_CLOSE_REQUEST,NOTIFICATION_APPLICATION_FOCUS_OUT] and dragging=="handle":
		dragging=""
		stage.handles.finish(self,false)
	if what==NOTIFICATION_WM_CLOSE_REQUEST:
		if exporting: return
		if not dialog_open: confirm_change(func(): get_tree().quit())

func test():
	await get_tree().process_frame
	var result=preload("res://tests/core/checks.gd").run(self)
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
	return LayerActions.duplicate_layer(self)

func transform_dialog():
	return LayerActions.transform_dialog(self)

func transform_island(delta,factor,angle):
	return LayerActions.transform_island(self,delta,factor,angle)

func autosave():
	FileActions.autosave(self)

func recover():
	FileActions.recover(self)

func recovery_dialog():
	FileActions.recovery_dialog(self)

func save_project(save_as=false):
	FileActions.save_project(self,save_as)

func request_open(path):
	FileActions.request_open(self,path)

func confirm_change(action):
	FileActions.confirm_change(self,action)

func joint_dialog():
	return PinActions.joint_dialog(self)

var brush=32.0
var mirror=false
var paint_strength=0.0

func mirror_toggle():
	MeshActions.mirror_toggle(self)

func mesh_dialog():
	return MeshActions.mesh_dialog(self)

func create_mesh(n,alpha):
	MeshActions.create_mesh(self,n,alpha)

func mesh_tool(i):
	MeshActions.mesh_tool(self,i)

func smooth_weights():
	MeshActions.smooth_weights(self)

func edit_mesh(p,right):
	return MeshActions.edit_mesh(self,p,right)

func paint_at(p):
	MeshActions.paint_at(self,p)

func map_track(a,fn):
	for tracks in a.get("tracks",{}).values():
		for k in tracks.get("p",[]): k.value=fn.call(k.value)
		for k in tracks.get("control",[]): k.value.world=fn.call(k.value.world)
		for k in tracks.get("relative",[]): k.value=fn.call(k.value)-fn.call(Vector2.ZERO)

func subject() -> Variant:
	if channel=="p" and stage.active>=0: return r.points[stage.active]
	if channel in r.Motion.LAYER_PROPERTIES and stage.selected>=0:
		var l=r.layers[stage.selected]
		if channel in ["turn","magnify"] and l.ids.size()>1: return null
		return l
	return null

func key_times():
	if channel=="order": return timeline.Tracks.times(r,timeline.active())
	var obj=subject()
	if obj==null: return r.keys.keys()
	return r.Motion.track(obj,r.current,channel).map(func(k): return k.t)

func record_property(prop):
	channel=prop
	record()

func current_curve():
	var item=timeline.active()
	if item.prop in ["variant","event","order"]: return "step"
	var k=timeline.Tracks.entry(r,item,int(round(frame)))
	return k.curve if k!=null else curve

func curve_name():
	var current=current_curve()
	if current is Array: return "贝塞尔曲线"
	return "曲线 · 线性" if current=="linear" else "曲线 · 阶跃"

func edit_curve():
	var marks=timeline.selections.duplicate()
	if marks.is_empty(): marks=[{"lane":timeline.active(),"t":int(round(frame))}]
	marks=marks.filter(func(m): return m.lane.prop not in ["event","variant","order","control"])
	if marks.is_empty():
		refresh("绘制顺序、贴图和事件为瞬时切换，不参与连续插值")
		return
	var batch=timeline.Tracks.gather(r,marks)
	playing=false
	dialog_open=true
	var d=ConfirmationDialog.new()
	d.title="出段曲线 · "+("新关键帧的默认插值" if batch.is_empty() else "%d 个关键帧"%batch.size())
	d.ok_button_text="应用"
	d.cancel_button_text="取消"
	add_child(d)
	var graph=preload("res://editor/animation/curve_editor.gd").new()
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

const Clips=preload("res://editor/animation/clips.gd")

func switch_clip(title,t=0):
	ClipActions.switch_clip(self,title,t)

func clip_menu(creating=false):
	ClipActions.clip_menu(self,creating)

func new_clip():
	ClipActions.new_clip(self)

func manage_clip(index):
	ClipActions.manage_clip(self,index)

func next_clip():
	ClipActions.next_clip(self)

func clip_settings(scale_keys=false):
	return ClipActions.clip_settings(self,scale_keys)

func retime(length,fps,scale_keys):
	ClipActions.retime(self,length,fps,scale_keys)

func add_event():
	ClipActions.add_event(self)

func toggle_onion():
	onion=not onion
	ghosts()
	queue_redraw()

func ghosts():
	stage.ghosts.clear()
	stage.trajectory.clear()
	if not onion or playing or exporting: return
	OnionPreview.draw(r,stage,frame,ghost_count,ghost_step,show_path)

func add_effect(id):
	Appearance.add_effect(self,id)

func effect_form(j):
	return Appearance.effect_form(self,j)

func effect_action(j,action):
	Appearance.effect_action(self,j,action)

func import_psd(path,notices):
	return FileActions.import_psd(self,path,notices)

func skin_dialog():
	Appearance.skin_dialog(self)

func save_skin(title):
	Appearance.save_skin(self,title)

func apply_skin(title):
	Appearance.apply_skin(self,title)

func compare():
	var vp=SubViewport.new()
	vp.size=Vector2i(1024,1024)
	vp.transparent_bg=true
	vp.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var player=preload("res://addons/anchor/playback/motion_player.gd").new()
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
	if channel=="order": channel="pose"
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
