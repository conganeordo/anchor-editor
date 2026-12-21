extends ConfirmationDialog

const Plan=preload("res://editor/rigging/binding_plan.gd")
var host
var plan=Plan.new()
var current=0
var canvas=Control.new()
var rows=VBoxContainer.new()
var details=Label.new()
var status=Label.new()
var checks=[]
var labels=[]
var shared=Button.new()
var clear=Button.new()
var reset=Button.new()
var scanned=false

static func launch(e):
	var dialog=load("res://editor/rigging/binding_dialog.gd").new()
	dialog.build(e)

func build(e):
	host=e
	plan.prepare(host.r,host.recent_split,host.stage.selected)
	if plan.items.is_empty():
		host.refresh("请选择可见、未锁定且未绑定的原始图层")
		queue_free()
		return
	e.playing=false
	e.dialog_open=true
	e.add_child(self)
	name="BindingAssistant"
	title="辅助绑定"
	cancel_button_text="取消"
	dialog_hide_on_ok=false
	confirmed.connect(commit)
	canceled.connect(e.close_dialog.bind(self))
	var body=VBoxContainer.new()
	add_child(body)
	var bar=HBoxContainer.new()
	body.add_child(bar)
	for b in [shared,clear,reset]:bar.add_child(b)
	shared.text="查找共享点"
	shared.pressed.connect(find_shared)
	clear.text="全不选"
	clear.pressed.connect(func():select_all(false))
	reset.text="仅选独立点"
	reset.pressed.connect(func():select_all(true))
	bar.add_spacer(false)
	bar.add_child(status)
	var panels=HBoxContainer.new()
	panels.size_flags_vertical=Control.SIZE_EXPAND_FILL
	body.add_child(panels)
	var scroll=ScrollContainer.new()
	scroll.custom_minimum_size.x=260
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	panels.add_child(scroll)
	scroll.add_child(rows)
	rows.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	canvas.custom_minimum_size=Vector2(340,280)
	canvas.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	canvas.mouse_default_cursor_shape=Control.CURSOR_CROSS
	canvas.draw.connect(paint)
	canvas.gui_input.connect(point_input)
	panels.add_child(canvas)
	body.add_child(details)
	var help=Label.new()
	help.text="勾选要添加的点。点击名称后在图上单击调整位置，右键复位。橙色表示实色余量不足 3 px。"
	body.add_child(help)
	for i in plan.items.size():
		if plan.items[i].id==host.stage.selected:current=i
	append_rows("独立锚点")
	refresh()
	popup_centered_clamped(Vector2i(850,600),0.9)
	reveal.call_deferred(current)

func append_rows(title_text):
	var title_label=Label.new()
	title_label.text=title_text
	rows.add_child(title_label)
	for i in range(checks.size(),plan.candidates.size()):
		var row=plan.candidates[i]
		var line=HBoxContainer.new()
		rows.add_child(line)
		var check=CheckBox.new()
		check.button_pressed=row.enabled
		check.toggled.connect(toggle.bind(i))
		checks.append(check)
		line.add_child(check)
		var b=Button.new()
		b.text="%d   "%[i+1]+" + ".join(row.owners.map(func(item):return item.layer.title))
		b.tooltip_text=b.text
		b.alignment=HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text=true
		b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		b.toggle_mode=true
		b.pressed.connect(focus_row.bind(i))
		labels.append(b)
		line.add_child(b)

func find_shared():
	if scanned:return
	scanned=true
	shared.disabled=true
	var first=checks.size()
	var tick=Time.get_ticks_msec()
	for i in plan.items.size():
		for j in range(i+1,plan.items.size()):
			plan.pair(i,j)
			if Time.get_ticks_msec()-tick>16:
				shared.text="检查重叠 %d / %d"%[i+1,plan.items.size()]
				await get_tree().process_frame
				if not is_inside_tree() or not visible:return
				tick=Time.get_ticks_msec()
	var n=plan.candidates.size()-first
	shared.text="找到 %d 个共享点"%n
	if n==0:
		details.text="未找到实色重叠，可先调整摆放或手动共享锚点"
		return
	append_rows("共享锚点 · 勾选后生效")
	focus_row(first)
	reveal.call_deferred(first)

func reveal(i):
	await get_tree().process_frame
	if is_inside_tree():rows.get_parent().ensure_control_visible(labels[i])

func select_all(singles):
	for i in checks.size():
		var row=plan.candidates[i]
		row.enabled=singles and row.owners.size()==1
		checks[i].set_pressed_no_signal(row.enabled)
	refresh()

func toggle(value,i):
	plan.candidates[i].enabled=value
	focus_row(i)

func focus_row(i):
	current=i
	refresh()

func refresh():
	var count=0
	for i in checks.size():
		var row=plan.candidates[i]
		if row.enabled:count+=1
		labels[i].set_pressed_no_signal(i==current)
		labels[i].modulate=Color("ffbc83") if row.margin<3 else Color.WHITE
	get_ok_button().disabled=count==0
	ok_button_text="绑定 %d 个锚点"%count
	status.text="可用 %d 层   跳过 %d 层"%[plan.items.size(),plan.skipped]
	status.tooltip_text="跳过已绑定、隐藏、锁定、空白、已变换或带网格和效果的图层"
	var active=plan.candidates[current]
	details.text="当前 #%d    X %.1f    Y %.1f    实色余量 %s px"%[current+1,active.p.x,active.p.y,"≥32" if active.margin==32 else str(active.margin)]
	if not active.enabled:details.text+="    未勾选"
	canvas.queue_redraw()

func factor():
	var scale=(canvas.size-Vector2(32,32))/plan.bounds.size
	return minf(scale.x,scale.y)

func screen(p):
	return canvas.size*0.5+(p-plan.bounds.get_center())*factor()

func paint():
	canvas.draw_rect(Rect2(Vector2.ZERO,canvas.size),Color("161619"))
	canvas.draw_set_transform(screen(Vector2.ZERO),0,Vector2.ONE*factor())
	for item in plan.items:
		var l=item.layer
		var alpha=1.0 if item in plan.candidates[current].owners else 0.48
		canvas.draw_texture_rect(l.assets[l.variant].tex,Rect2(l.origin,l.size),false,Color(1,1,1,alpha*l.get("opacity",1.0)))
	canvas.draw_set_transform(Vector2.ZERO,0,Vector2.ONE)
	for i in plan.candidates.size():
		var row=plan.candidates[i]
		if not row.enabled and i!=current:continue
		var p=screen(row.p)
		var c=Color("ffc173") if row.margin<3 else Color("9bafff")
		canvas.draw_circle(p,7,Color("171722"))
		canvas.draw_circle(p,4,c)
		if i==current:canvas.draw_circle(p,10,Color.WHITE,false,2,true)
		canvas.draw_string(ThemeDB.fallback_font,p+Vector2(10,-5),str(i+1),HORIZONTAL_ALIGNMENT_LEFT,-1,14,Color.WHITE)

func point_input(event):
	if not event is InputEventMouseButton or not event.pressed:return
	if event.button_index not in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]:return
	var pos=plan.bounds.get_center()+(event.position-canvas.size*0.5)/factor()
	if event.button_index==MOUSE_BUTTON_RIGHT:pos=plan.candidates[current].initial
	if not plan.place(current,pos):
		details.text="请在所选图层的共同范围内放点"
		return
	refresh()

func commit():
	if plan.apply(host):host.close_dialog(self)
	else:details.text="无法绑定，请检查点是否在对应图层内"
