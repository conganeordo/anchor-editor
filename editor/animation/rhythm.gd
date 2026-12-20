extends ConfirmationDialog
const Tracks=preload("tracks.gd")
const Motion=preload("res://addons/anchor/core/motion.gd")
var host
var batch=[]
var shift=SpinBox.new()
var stagger=SpinBox.new()
var move_events=CheckBox.new()
var wrap=CheckBox.new()
var backwards=CheckBox.new()
var report=TextEdit.new()
var graph=Control.new()
var anchor=OptionButton.new()
var notes=Label.new()
var profile={}
var result={}

static func group_id(lane):
	if lane.idx<0: return lane.prop
	return ("pin" if lane.prop in ["p","relative","control"] else "layer")+str(lane.idx)

static func key_id(lane,t):
	return str([lane.idx,lane.prop,t])

# Build a complete move before touching any source keys, including keys
# vacating the destination. Events move by the group offset only.
static func plan(r,items,offset,step,events=false,loop=false,reverse=false):
	var groups=[]
	var moves=[]
	var occupied={}
	var targets={}
	var lines=[]
	var errors=[]
	var seen={}
	for m in items:
		var lane=m.lane
		if lane.prop=="event" and not events: continue
		var key=key_id(lane,m.key.t)
		if occupied.has(key): continue
		occupied[key]=true
		var g=group_id(lane)
		if lane.prop!="event" and g not in groups: groups.append(g)
		moves.append({"lane":lane,"key":m.key.duplicate(true),"group":g})
	if reverse: groups.reverse()
	var seams={}
	for m in moves:
		var lane=m.lane
		var delta=offset+step*maxi(0,groups.find(m.group))
		var t=m.key.t+delta
		var times=Tracks.times(r,lane)
		if not Tracks.compatible(r,lane,m.key): errors.append(lane.title+" · 锁定或不兼容")
		if lane.prop=="event" and times.count(m.key.t)>1: errors.append("同帧有多个事件，请分开编辑")
		if loop and delta!=0 and lane.prop in ["p","relative","opacity","magnify","turn"]:
			var first=Tracks.entry(r,lane,0)
			var last=Tracks.entry(r,lane,r.duration)
			if first!=null and last!=null and (occupied.has(key_id(lane,0)) or occupied.has(key_id(lane,r.duration))):
				if first.value!=last.value or not occupied.has(key_id(lane,0)) or not occupied.has(key_id(lane,r.duration)):
					errors.append(lane.title+" · 循环首尾需同时选中且值相同")
				elif m.key.t==r.duration:
					m.skip=true
					continue
				else:
					seams[key_id(lane,0)]=[lane,posmod(-delta,r.duration)]
			t=posmod(t,r.duration)
		elif loop and delta!=0 and (t<0 or t>=r.duration):
			t=posmod(t,r.duration)
		if t<0 or t>r.duration: errors.append("%s · %d 越界"%[lane.title,t])
		var destination=key_id(lane,t)
		if targets.has(destination) or (t in times and not occupied.has(destination)):
			errors.append("%s · 第 %d 帧冲突"%[lane.title,t])
		targets[destination]=true
		m.target=t
		if lane.prop=="event": lines.append("事件 %s · %d → %d"%[m.key.value,m.key.t,t])
		if not seen.has(m.group):
			seen[m.group]=true
			lines.append("%s   %+d 帧"%[lane.title,delta])
		if t==0 or t==r.duration or t!=m.key.t+delta:
			lines.append("%s · 边界 %d → %d"%[lane.title,m.key.t,t])
	if moves.is_empty(): errors.append("请先在时间轴选择要移动的关键帧")
	var extra=[]
	for rec in seams.values():
		var lane=rec[0]
		var source=Motion.track(Tracks.subject(r,lane),r.current,Tracks.property(lane))
		for t in [0,r.duration]:
			if not occupied.has(key_id(lane,t)): continue
			if targets.has(key_id(lane,t)): continue
			extra.append({"lane":lane,"key":{"value":Motion.sample(source,rec[1]),"curve":"linear"},"target":t})
	lines.push_front("%d 键 · %d 组 · 事件%s · 接触区间保持原位"%[moves.size(),groups.size(),"随整组平移" if events else "不移动"])
	return {"moves":moves,"extra":extra,"errors":errors,"lines":lines}

static func apply(e,p):
	if not p.errors.is_empty(): return false
	e.remember()
	for m in p.moves: Tracks.erase(e.r,m.lane,m.key.t)
	e.timeline.detach()
	for m in p.moves+p.extra:
		if m.get("skip",false): continue
		Tracks.insert(e.r,m.lane,m.key,m.target)
		e.timeline.selections.append({"lane":m.lane,"t":m.target})
	e.seek(e.frame)
	e.timeline.reveal()
	return true

static func profile_of(r,id):
	var speeds=[]
	var angular=[]
	var accel=[]
	var warnings=[]
	var velocity=[]
	if id<0 or id>=r.points.size(): return {}
	var parent=r.points[id].get("parent",-1)
	var prev
	var direction
	for t in r.duration+1:
		r.sample(t)
		var p=r.points[id].p
		var axis=p-r.points[parent].p if parent>=0 else Vector2.ZERO
		if t:
			var v=(p-prev)*r.fps
			var prior=velocity.back() if velocity else v
			if prior.length()>1 and v.length()<0.01: warnings.append("%d 突停"%(t-1))
			if v.dot(prior)<0 and minf(v.length(),prior.length())>1: warnings.append("%d 反向"%(t-1))
			velocity.append(v)
			speeds.append(v.length())
			angular.append(rad_to_deg(direction.angle_to(axis))*r.fps if direction.length()>0.001 and axis.length()>0.001 else 0.0)
			accel.append((v-prior).length()*r.fps)
		prev=p
		direction=axis
	var gap=velocity[0].distance_to(velocity.back())
	if gap>1: warnings.append("首尾速度差 %.1f px/s"%gap)
	return {"series":[speeds,angular,accel],"warnings":warnings,"gap":gap,"parent":parent}

# Make position lanes editable without discarding the original pose channel.
static func extract(e):
	var r=e.r
	var ids=e.stage.multi.duplicate()
	if ids.is_empty() and e.stage.selected>=0: ids.assign(r.layers[e.stage.selected].ids)
	if ids.is_empty() and e.stage.active>=0: ids.append(e.stage.active)
	if ids.is_empty() or r.keys.is_empty():
		e.refresh("先框选锚点或选图层，并确保当前片段有姿势帧")
		return false
	for id in ids:
		var pin=r.points[id]
		if e.locked_point(id) or r.locked(id) or pin.has("attachment") or not Motion.track(pin,r.current,"p").is_empty() or not Motion.track(pin,r.current,"relative").is_empty():
			e.refresh("有锁定、局部继承或已有位置轨道的点，未更改")
			return false
	e.remember()
	e.timeline.detach()
	for id in ids:
		var lane=Tracks.lane("p",id,r.points[id].get("title",str(id+1)))
		for t in r.keys:
			Motion.put(Motion.track(r.points[id],r.current,"p",true),t,r.keys[t].p[id],r.keys[t].get("curve","linear"))
			e.timeline.selections.append({"lane":lane,"t":t})
	e.animating=true
	e.seek(e.frame)
	e.timeline.reveal()
	e.refresh("已从姿势提取位置轨道，可执行批量错峰")
	return true

static func open(e):
	var d=load("res://editor/animation/rhythm.gd").new()
	e.add_child(d)
	d.build(e)
	return d

func build(e):
	host=e
	e.dialog_open=true
	e.playing=false
	title="时间轴 · 批量错峰与速度曲线"
	ok_button_text="应用所选关键帧"
	cancel_button_text="关闭"
	dialog_hide_on_ok=false
	batch=Tracks.gather(e.r,e.timeline.selections)
	var box=VBoxContainer.new()
	add_child(box)
	var bar=HBoxContainer.new()
	box.add_child(bar)
	for spec in [[shift,"整组平移"],[stagger,"每组延迟"]]:
		var f=spec[0]
		f.prefix=spec[1]
		f.min_value=-e.r.duration
		f.max_value=e.r.duration
		f.custom_minimum_size.x=150
		bar.add_child(f)
		f.value_changed.connect(refresh.unbind(1))
	for spec in [[move_events,"移动所选事件"],[wrap,"跨循环"],[backwards,"倒序"]]:
		spec[0].text=spec[1]
		bar.add_child(spec[0])
		spec[0].toggled.connect(refresh.unbind(1))
	report.custom_minimum_size=Vector2(690,115)
	report.editable=false
	box.add_child(report)
	for i in e.r.points.size(): anchor.add_item(e.r.points[i].get("title","锚点 "+str(i+1)))
	if e.stage.active>=0: anchor.select(e.stage.active)
	anchor.item_selected.connect(replot.unbind(1))
	box.add_child(anchor)
	graph.custom_minimum_size=Vector2(690,205)
	graph.draw.connect(draw_plot)
	box.add_child(graph)
	notes.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	box.add_child(notes)
	confirmed.connect(func():
		if apply(host,result): host.close_dialog(self))
	canceled.connect(host.close_dialog.bind(self))
	refresh()
	popup_centered()

func refresh():
	result=plan(host.r,batch,int(shift.value),int(stagger.value),move_events.button_pressed,wrap.button_pressed,backwards.button_pressed)
	report.text="\n".join(result.errors+result.lines)
	get_ok_button().disabled=not result.errors.is_empty()
	replot()

func replot():
	if anchor.selected<0: return
	var r=host.Doc.decode(host.Doc.encode(host.r))
	if not r: return
	r.ensure_rest()
	if result.errors.is_empty():
		for m in result.moves: Tracks.erase(r,m.lane,m.key.t)
		for m in result.moves+result.extra:
			if not m.get("skip",false): Tracks.insert(r,m.lane,m.key,m.target)
	r.native.prepare(r,true)
	r.native.frozen=true
	profile=profile_of(r,anchor.selected)
	notes.text=("原始轨迹" if result.errors else "移动后预览")+" · "+("无上游，角速度显示为零。 " if profile.parent<0 else "")+"仅提示，保留刻意停顿。 "+"   ".join(profile.warnings.slice(0,7))
	graph.queue_redraw()

func draw_plot():
	if profile.is_empty(): return
	for k in 3:
		var series=profile.series[k]
		var peak=maxf(absf(series.min()),absf(series.max()))
		var color=[Color("75c8ff"),Color("ffbc68"),Color("bf92fc")][k]
		var y=k*68
		var baseline=y+(41 if k==1 else 63)
		graph.draw_line(Vector2(0,baseline),Vector2(graph.size.x,baseline),Color("474750"))
		graph.draw_string(ThemeDB.fallback_font,Vector2(0,y+13),["速度 px/s","角速度 °/s","加速度 px/s²"][k]+"   峰值 %.1f"%peak,HORIZONTAL_ALIGNMENT_LEFT,-1,13,color)
		var pts=PackedVector2Array()
		for t in series.size(): pts.append(Vector2(t*graph.size.x/maxi(1,series.size()-1),baseline-series[t]/maxf(peak,0.001)*(21 if k==1 else 42)))
		if pts.size()>1: graph.draw_polyline(pts,color,1.5,true)
