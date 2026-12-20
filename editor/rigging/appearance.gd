extends RefCounted

static func variant_library(host):
	if host.stage.selected<0: return
	if host.r.layers[host.stage.selected].get("locked",false):
		host.refresh("请先解锁图层")
		return
	host.playing=false
	host.dialog_open=true
	var d=preload("res://editor/ui/variant_dialog.gd").new()
	host.add_child(d)
	d.init(host)
	d.popup_centered(Vector2i(545,440))

static func apply_variant(host,slot):
	if host.stage.selected<0: return
	var l=host.r.layers[host.stage.selected]
	if slot<0 or slot>=l.assets.size() or l.variant==slot: return
	host.remember()
	l.variant=slot
	if host.auto_key and host.animating: host.record_property("variant")
	host.refresh("已切换至 "+host.Variants.label(l,slot))

static func cycle(host):
	var l=host.r.layers[host.stage.selected]
	if l.assets.size()<2:
		host.refresh("先添加第二张贴图，示例鞋子可直接换色")
		return
	host.apply_variant((l.variant+1)%l.assets.size())

static func add_effect(host,id):
	if host.stage.selected<0 or id not in host.r.Effects.types(): return
	host.remember()
	var l=host.r.layers[host.stage.selected]
	if not l.has("effects"): l.effects=[]
	l.effects.append(host.r.Effects.create(id))
	host.refresh("效果按从上到下顺序执行，点击效果名调整参数")

static func effect_form(host,j):
	var fx=host.r.layers[host.stage.selected].effects[j]
	var labels={"强度 / 碰撞半径":fx.amount,"每片段周期数":fx.cycles,"弹簧阻尼":fx.damping,"碰撞中心 X":fx.x,"碰撞中心 Y":fx.y}
	if fx.id in host.r.Effects.SECONDARY: labels={"强度":fx.amount,"周期":fx.cycles,"阻尼":fx.damping,"延迟（帧）":fx.x,"范围（px）":fx.y}
	host.form(fx.id,labels,func(v):
		if not v.all(func(t): return t.is_valid_float()): return
		host.remember()
		fx.amount=clampf(v[0].to_float(),-5000,5000)
		fx.cycles=clampi(v[1].to_int(),1,100)
		fx.damping=clampf(v[2].to_float(),0.01,5)
		fx.x=v[3].to_float()
		fx.y=v[4].to_float()
		host.refresh())

static func effect_action(host,j,action):
	var stack=host.r.layers[host.stage.selected].effects
	if action in ["up","remove"]:
		host.timeline.detach()
		host.timeline.copied.clear()
	host.remember()
	match action:
		"toggle": stack[j].enabled=not stack[j].enabled
		"up":
			if j>0: stack.insert(j-1,stack.pop_at(j))
		"remove": stack.remove_at(j)
	host.refresh()

static func skin_dialog(host):
	host.form("将当前各层贴图保存为套装",{"套装名称":"套装 "+str(host.r.skin_names().size()+1)},func(v): host.save_skin(v[0].strip_edges()))

static func save_skin(host,title):
	if title.is_empty(): return
	host.remember()
	for l in host.r.layers:
		if not l.has("skins"): l.skins={}
		l.skins[title]=l.variant
	host.refresh("已保存套装 "+title)

static func apply_skin(host,title):
	host.remember()
	if host.auto_key and host.animating: host.ensure_record_base()
	var t=int(round(host.frame))
	for i in host.r.layers.size():
		var l=host.r.layers[i]
		if not l.get("skins",{}).has(title): continue
		var old=l.variant
		l.variant=l.skins[title]
		if host.auto_key and host.animating:
			var track=host.r.Motion.track(l,host.r.current,"variant",true)
			if t>0 and track.is_empty(): host.r.Motion.put(track,0,old,"step")
			host.r.Motion.put(track,t,l.variant,"step")
	host.channel="variant"
	host.refresh("已应用套装 "+title)
