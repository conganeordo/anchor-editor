extends AcceptDialog
const Quality=preload("quality.gd")
const Bake=preload("bake.gd")
const Player=preload("res://addons/anchor/playback/anchor_player.gd")
const Clips=preload("../animation/clip_actions.gd")
var host
var titles=[]
var report=ItemList.new()
var info=Label.new()
var status=Label.new()
var ignore=Button.new()
var run_button=Button.new()
var marked={}
var path=""
var scan
var busy=false
var cycles=CheckBox.new()

static func open(e,names=[],loop=true):
	var dialog=load("res://editor/export/quality_dialog.gd").new()
	e.add_child(dialog)
	dialog.setup(e,names,loop)
	return dialog

func setup(e,names,loop):
	host=e
	e.playing=false
	e.dialog_open=true
	titles=names if names else e.r.clips.keys()
	title="动画质量体检 · 双击定位源帧"
	ok_button_text="关闭"
	if e.session.path!="":
		path="user://quality-"+ProjectSettings.globalize_path(e.session.path).sha256_text()+".cfg"
		var saved=ConfigFile.new()
		if saved.load(path)==OK: marked=saved.get_value("report","intentional",{})
	var box=VBoxContainer.new()
	add_child(box)
	box.add_child(info)
	report.custom_minimum_size=Vector2(790,352)
	report.item_activated.connect(jump)
	report.item_selected.connect(detail)
	box.add_child(report)
	status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	status.custom_minimum_size.y=48
	box.add_child(status)
	var row=HBoxContainer.new()
	box.add_child(row)
	cycles.text="检查循环速度差"
	cycles.button_pressed=loop
	row.add_child(cycles)
	run_button.text="重新检查"
	run_button.pressed.connect(review)
	row.add_child(run_button)
	ignore.text="标记 / 撤销有意效果"
	ignore.pressed.connect(toggle)
	row.add_child(ignore)
	var go=Button.new()
	go.text="定位源帧"
	go.pressed.connect(func():
		if report.is_anything_selected(): jump(report.get_selected_items()[0]))
	row.add_child(go)
	canceled.connect(host.close_dialog.bind(self))
	confirmed.connect(host.close_dialog.bind(self))
	popup_centered()
	review()

func line(row):
	var flag="✓ " if marked.has(Quality.identity(row)) else ""
	return "%s%s · %s   f%.2f   %s   %s   %.4f / %.4f %s"%[flag,row.phase,row.clip,row.frame,row.object,row.kind,row.value,row.limit,row.unit]

func detail(i):
	status.text=line(scan.entries[i])+"\n实测值 / 阈值。过渡条目跳至目标片段的对应时刻。"

func toggle():
	if busy or not report.is_anything_selected(): return
	var i=report.get_selected_items()[0]
	var id=Quality.identity(scan.entries[i])
	if marked.has(id): marked.erase(id)
	else: marked[id]=true
	if path!="":
		var save=ConfigFile.new()
		save.set_value("report","intentional",marked)
		save.save(path)
	report.set_item_text(i,line(scan.entries[i]))
	detail(i)
	summary()

func summary():
	var n=0
	for row in scan.entries:
		if not marked.has(Quality.identity(row)): n+=1
	info.text="采样 %d 次 · 待复核 %d · 有意效果 %d · 实色轮廓为抽样"%[scan.tests,n,scan.entries.size()-n]

func jump(i):
	if busy: return
	var row=scan.entries[i]
	if row.index>=0: host.select(row.index)
	if row.pin>=0: host.stage.active=row.pin
	Clips.switch_clip(host,row.clip,row.frame)
	host.timeline.reveal()
	host.close_dialog(self)

func review():
	if busy: return
	busy=true
	run_button.disabled=true
	cycles.disabled=true
	ignore.disabled=true
	report.clear()
	status.text="按导出取景检查全部源帧。逐帧对照实时播放与 AVM1 编码，模拟相邻切换和中途打断。"
	scan=Quality.new()
	var src=host.Doc.encode(host.r)
	var r=host.Doc.decode(src)
	var baked=host.Doc.decode(src)
	var actor=Player.new()
	add_child(actor)
	actor.set_process(false)
	actor.visible=false
	actor.playing=false
	actor.smooth_fade=true
	if not r or not baked or not actor.install(host.Doc.decode(src)):
		info.text="无法检查，请先校验工程"
		busy=false
		run_button.disabled=false
		cycles.disabled=false
		actor.queue_free()
		return
	for x in [r,baked]:
		for clip in x.clips.values():
			if not clip.has("rest"): clip.rest=x.pose()
		x.native.prepare(x,true)
		x.native.frozen=true
	for j in titles.size():
		var clip=titles[j]
		info.text="正在检查 "+clip
		r.current=clip
		baked.current=clip
		actor.play_clip(clip)
		scan.reset()
		for t in r.duration:
			if t%8==0:
				info.text="检查 %s   %d / %d"%[clip,t,r.duration]
				await host.get_tree().process_frame
				if not is_instance_valid(self) or not visible: return
			r.sample(t,1.0,false,false,true)
			var geo=r.geometry_all(true)
			actor.seek(t)
			scan.inspect(r,geo,t)
			scan.compare_frame(r,geo,t,Bake.sample(baked,t),actor.view.geo)
		if cycles.button_pressed:
			r.sample(r.duration,1.0,false,false,true)
			scan.movement(r,r.duration)
			scan.loop_end(r,r.duration)
		if titles.size()>1:
			var target=titles[(j+1)%titles.size()]
			var last=titles[(j+2)%titles.size()]
			scan.reset(clip+" → "+target)
			actor.play_contact_synced(target,0.15)
			for k in 13:
				if k==4:
					scan.phase=target+" ↪ "+last+" 打断"
					actor.play_contact_synced(last,0.15)
				actor.advance(1.0/60)
				scan.inspect(actor.view.rig,actor.view.geo,actor.view.rig.cursor)
	actor.queue_free()
	for row in scan.entries: report.add_item(line(row))
	summary()
	status.text="点击查看实测值，双击跳转。标记保存在本机，未保存工程仅在本次窗口有效。"
	busy=false
	run_button.disabled=false
	cycles.disabled=false
	ignore.disabled=false
