extends RefCounted
# The editor owns controls and commands. Only rebuild when selection or state changes.
var editor: WeakRef
var e:
	get: return editor.get_ref()
var tree=preload("res://layer_tree.gd").new()
var scroller=ScrollContainer.new()
var inspector=VBoxContainer.new()
var tab=0
var building=false
var stale=true
var collapsed={}
var prev_id=-1
var prev_layer=-1
var search=LineEdit.new()

func setup(owner):
	editor=weakref(owner)
	owner.theme=Theme.new()
	owner.theme.default_font=owner.font
	owner.theme.default_font_size=14
	style_theme(owner.theme)
	owner.add_child(tree)
	owner.add_child(search)
	search.placeholder_text="搜索图层或组"
	search.text_changed.connect(func(_t): stale=true)
	tree.hide_root=true
	tree.columns=3
	tree.set_column_expand(1,false)
	tree.set_column_expand(2,false)
	tree.set_column_custom_minimum_width(1,26)
	tree.set_column_custom_minimum_width(2,26)
	tree.set_column_title(0,"名称")
	tree.set_column_title(1,"显")
	tree.set_column_title(2,"锁")
	tree.column_titles_visible=true
	tree.add_theme_constant_override("inner_item_margin_top",3)
	tree.add_theme_constant_override("inner_item_margin_bottom",3)
	tree.add_theme_constant_override("v_separation",5)
	tree.blocked=func(): return e.exporting or e.dialog_open or not search.text.is_empty()
	tree.move_requested.connect(e.reorder_layer)
	tree.item_selected.connect(chosen)
	tree.item_edited.connect(toggled)
	tree.item_collapsed.connect(folded)
	tree.item_activated.connect(func(): e.edit_name())
	owner.add_child(scroller)
	scroller.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroller.add_child(inspector)
	inspector.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	inspector.add_theme_constant_override("separation",8)
	for side in [0,1]:
		var grip=ColorRect.new()
		owner.add_child(grip)
		grip.color=Color("343b48")
		grip.mouse_default_cursor_shape=Control.CURSOR_HSIZE
		grip.name="Grip"+str(side)
		grip.gui_input.connect(resize_panel.bind(side))

func layout():
	search.position=Vector2(10,107)
	search.size=Vector2(e.LEFT-20,32)
	tree.position=Vector2(10,146)
	tree.size=Vector2(e.LEFT-20,e.size.y-e.timeline_height-202)
	scroller.position=Vector2(e.size.x-e.RIGHT+14,102)
	scroller.size=Vector2(e.RIGHT-26,e.size.y-e.timeline_height-114)
	for side in [0,1]:
		var grip=e.get_node("Grip"+str(side))
		grip.position=Vector2(e.LEFT-2 if not side else e.size.x-e.RIGHT-2,56)
		grip.size=Vector2(4,e.size.y-e.timeline_height-56)

func resize_panel(event,side):
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		if side: e.RIGHT=clampi(e.RIGHT-int(event.relative.x),245,mini(450,e.size.x-e.LEFT-570))
		else: e.LEFT=clampi(e.LEFT+int(event.relative.x),220,mini(440,e.size.x-e.RIGHT-570))
		e.layout(false)
		e.queue_redraw()

func folded(item):
	if not building: collapsed[item.get_text(0)]=item.collapsed

func chosen():
	if building: return
	var item=tree.get_selected()
	if item and item.get_metadata(0)!=null:
		e.timeline.detach()
		e.select(item.get_metadata(0))
		tree.release_focus()

func toggled():
	if building: return
	var item=tree.get_edited()
	var col=tree.get_edited_column()
	var i=item.get_metadata(0)
	if i==null: return
	if col==1: e.visibility(i)
	if col==2: e.layer_value("locked",item.is_checked(2),i)
	tree.release_focus()

func button(parent,title,action,on=false):
	var b=Button.new()
	b.text=title
	b.focus_mode=Control.FOCUS_NONE
	b.custom_minimum_size.y=31
	b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	b.toggle_mode=on
	b.button_pressed=on
	b.clip_text=true
	if on:
		b.add_theme_color_override("font_pressed_color",Color("68edc5"))
	b.pressed.connect(func():
		if not e.exporting:
			action.call()
			stale=true)
	parent.add_child(b)
	return b

func row():
	var box=HBoxContainer.new()
	inspector.add_child(box)
	return box

func heading(title):
	var label=Label.new()
	label.text=title
	label.clip_text=true
	label.add_theme_color_override("font_color",Color("72e2c2"))
	label.custom_minimum_size.y=26
	inspector.add_child(label)

func field(title,value,action):
	var h=row()
	var label=Label.new()
	label.text=title
	label.custom_minimum_size.x=75
	h.add_child(label)
	var input=LineEdit.new()
	input.text=str(value)
	input.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	h.add_child(input)
	input.text_submitted.connect(func(t):
		if not e.exporting: action.call(t)
		input.release_focus()
		stale=true)
	input.tooltip_text="按 Enter 确认"

func update():
	if prev_id!=e.stage.active or prev_layer!=e.stage.selected: stale=true
	if not stale: return
	stale=false
	building=true
	prev_id=e.stage.active
	prev_layer=e.stage.selected
	tree.clear()
	var root=tree.create_item()
	var groups={}
	for j in range(e.r.layers.size()-1,-1,-1):
		var l=e.r.layers[j]
		var group=l.get("group","")
		if not search.text.is_empty() and not (group+" "+l.title).containsn(search.text): continue
		if group!="" and not groups.has(group):
			var folder=tree.create_item(root)
			folder.set_text(0,group)
			folder.set_custom_color(0,Color("6be6bf"))
			folder.collapsed=collapsed.get(group,false)
			groups[group]=folder
		var item=tree.create_item(groups.get(group,root))
		item.set_metadata(0,j)
		item.set_text(0,l.title)
		item.set_icon(0,l.assets[l.variant].thumbnail)
		item.set_icon_max_width(0,28)
		item.set_custom_color(0,Color('70ebc8') if j==prev_layer else (Color('dbe3ef') if l.visible else Color('7a8495')))
		item.set_tooltip_text(0,l.title+"  ·  "+str(int(l.size.x))+" × "+str(int(l.size.y))+"\n拖动排序或移入组，双击重命名")
		for col in [1,2]:
			item.set_cell_mode(col,TreeItem.CELL_MODE_CHECK)
			item.set_editable(col,true)
			item.set_checked(col,l.visible if col==1 else l.get("locked",false))
		if j==prev_layer: item.select(0)
	for c in inspector.get_children():
		inspector.remove_child(c)
		c.queue_free()
	build_inspector()
	building=false

func build_inspector():
	var i=e.stage.selected
	if i>=0:
		var l=e.r.layers[i]
		heading(l.title)
		var h=row()
		button(h,"重命名",e.edit_name)
		button(h,"复制",e.duplicate_layer)
		button(h,"分组",e.edit_name.bind("group"))
		h=row()
		button(h,"刚性",e.set_soft.bind(false),not l.soft)
		button(h,"柔性",e.set_soft.bind(true),l.soft)
		button(h,"风力",e.toggle_wind,l.get("wind",false))
		h=row()
		button(h,"贴图 %d/%d"%[l.variant+1,l.assets.size()],e.cycle)
		button(h,"＋ 添加贴图",e.browse.bind("variant"))
		button(inspector,"贴图库  ·  选择 / 替换 / 整理",e.variant_library)
		button(inspector,"精确变换  ·  位置 / 缩放 / 旋转",e.transform_dialog)
		if l.ids.size()<=1:
			button(inspector,"R  ·  画布旋转与缩放",e.toggle_handles,e.stage.handles.visible)
			field("旋转 °",snappedf(l.get("turn",0.0),0.01),e.change_numeric.bind("turn"))
			field("缩放 %",snappedf(l.get("magnify",1.0)*100,0.01),e.change_numeric.bind("magnify"))
		field("透明度 %",roundi(l.get("opacity",1.0)*100),e.change_opacity)
		h=row()
		for idx in 3: button(h,["绑定","网格","效果"][idx],show_tab.bind(idx),tab==idx)
		if tab==1:
			mesh_panel(l,i)
		elif tab==2:
			effects_panel(l)
		else:
			binding_panel(l)
	else:
		heading("拖入图片或从文件导入")
	workspace()

func show_tab(index):
	tab=index
	scroller.scroll_vertical=0
	stale=true

func mesh_panel(l,i):
	var h=row()
	button(h,"生成网格",e.mesh_dialog)
	button(h,"顶点",e.mesh_tool.bind(3),e.tool==3)
	button(h,"笔刷",e.mesh_tool.bind(4),e.tool==4)
	if l.has("weights"):
		h=row()
		button(h,"平滑",e.smooth_weights)
		button(h,"防翻转",e.layer_value.bind("protect",not l.get("protect",false),i),l.get("protect",false))
		button(h,"镜像",e.mirror_toggle,e.mirror)
func effects_panel(l):
	var h=row()
	button(h,"保存套装",e.skin_dialog)
	var skins=e.r.skin_names()
	if not skins.is_empty():
		var skin=OptionButton.new()
		h.add_child(skin)
		skin.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		skin.fit_to_longest_item=false
		skin.add_item("应用套装")
		for title in skins: skin.add_item(title)
		skin.item_selected.connect(func(k):
			if k>0 and not e.exporting: e.apply_skin(skins[k-1]))
	heading("效果堆栈")
	h=row()
	var options=OptionButton.new()
	options.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	options.fit_to_longest_item=false
	h.add_child(options)
	for name in e.r.Effects.types(): options.add_item(name)
	button(h,"＋ 添加",func(): e.add_effect(options.get_item_text(options.selected)))
	var stack=l.get("effects",[])
	for j in stack.size():
		h=row()
		var fx=stack[j]
		button(h,fx.id if fx.id in e.r.Effects.types() else "缺失",e.effect_form.bind(j),fx.enabled)
		button(h,"开关",e.effect_action.bind(j,"toggle"))
		button(h,"↑",e.effect_action.bind(j,"up"))
		button(h,"×",e.effect_action.bind(j,"remove"))
func binding_panel(l):
	heading("绑定点  ·  "+str(l.ids.size()))
	for k in l.ids:
		var a=e.r.points[k]
		button(inspector,("◆  " if a.fixed else "○  ")+a.get("title","锚点 "+str(k+1)),e.focus_point.bind(k),k==e.stage.active)
func workspace():
	var id=e.stage.active
	if id>=0:
		var a=e.r.points[id]
		heading(a.get("title","锚点 "+str(id+1)))
		var h=row()
		button(h,"命名",e.edit_name.bind("point"))
		button(h,"已固定" if a.fixed else "固定",e.fix.bind(id),a.fixed)
		button(h,"删除",e.remove_point)
		button(inspector,"关节角度 / 方向 / 权重 / 滑轨",e.joint_dialog)
		var owners=e.Bindings.owners(e.r,id)
		if owners.size()>1:
			heading("共享此点的图层 · "+str(owners.size()))
			if e.stage.selected in owners:
				h=row()
				button(h,"拆为独立点",e.edit_binding.bind(true))
				button(h,"仅解除本层",e.edit_binding.bind(false))
			for j in owners:
				button(inspector,e.r.layers[j].title,choose_owner.bind(j,id),j==e.stage.selected)
	heading("超出可达范围")
	var h=row()
	for j in 3: button(h,["限制","联动","拉伸"][j],e.set_mode.bind(j),e.r.mode==j)
	heading("工作区")
	h=row()
	button(h,"吸附 8px",e.toggle_snap,e.snap)
	button(h,"背景",e.cycle_bg)
	button(h,"恢复",e.recovery_dialog)
func choose_owner(index,id):
	e.select(index)
	e.focus_point(id)
	tree.ensure_cursor_is_visible()

func surface(hex_color,radius=5):
	var style=StyleBoxFlat.new()
	style.bg_color=Color(hex_color)
	style.set_corner_radius_all(radius)
	style.content_margin_left=6
	style.content_margin_right=6
	style.content_margin_top=4
	style.content_margin_bottom=4
	return style

func style_theme(theme):
	for type in ["Button","OptionButton"]:
		for state in ["normal","hover","pressed","hover_pressed","disabled"]:
			var color={"normal":"293140","hover":"38455a","pressed":"214e49","hover_pressed":"285f55","disabled":"202631"}[state]
			theme.set_stylebox(state,type,surface(color))
		theme.set_color("font_color",type,Color("dce4f1"))
		theme.set_color("font_pressed_color",type,Color("72efc6"))
		theme.set_color("font_hover_pressed_color",type,Color("96ffdb"))
	for state in ["selected","selected_focus"]:
		theme.set_stylebox(state,"Tree",surface("21443f"))
	theme.set_stylebox("hovered","Tree",surface("283344"))
	theme.set_stylebox("panel","Tree",surface("171d27"))
	theme.set_stylebox("title_button_normal","Tree",surface("242b38",2))
	theme.set_stylebox("normal","LineEdit",surface("111720"))
	theme.set_color("font_color","LineEdit",Color("d8e5f0"))
	theme.set_color("font_placeholder_color","LineEdit",Color("8e9db3"))
