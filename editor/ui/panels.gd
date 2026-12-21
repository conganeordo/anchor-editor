extends RefCounted
# The editor owns controls and commands. Only rebuild when selection or state changes.
const Icons=preload("res://editor/ui/icons.gd")
var folded_sections={}
var tree_signature=[]
var editor: WeakRef
var e:
	get: return editor.get_ref()
var tree=preload("res://editor/ui/layer_tree.gd").new()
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
	owner.theme.default_font_size=12
	style_theme(owner.theme)
	owner.add_child(tree)
	owner.add_child(search)
	search.placeholder_text="搜索图层或组"
	search.tooltip_text="搜索图层或组   Ctrl+F   ·   Esc 清空"
	search.right_icon=Icons.get_icon("search",14)
	search.clear_button_enabled=true
	search.text_changed.connect(func(_t): stale=true)
	tree.hide_root=true
	tree.columns=3
	tree.set_column_expand(1,false)
	tree.set_column_expand(2,false)
	tree.set_column_custom_minimum_width(1,23)
	tree.set_column_custom_minimum_width(2,23)
	tree.add_theme_constant_override("inner_item_margin_top",2)
	tree.add_theme_constant_override("inner_item_margin_bottom",2)
	tree.add_theme_constant_override("v_separation",3)
	tree.add_theme_constant_override("h_separation",4)
	tree.add_theme_constant_override("item_margin",10)
	tree.add_theme_constant_override("draw_guides",0)
	tree.add_theme_color_override("guide_color",Color.TRANSPARENT)
	tree.allow_rmb_select=true
	tree.blocked=func(): return e.exporting or e.dialog_open or not search.text.is_empty()
	tree.move_requested.connect(e.reorder_layer)
	tree.item_selected.connect(chosen)
	tree.gui_input.connect(tree_input)
	tree.item_collapsed.connect(folded)
	tree.item_activated.connect(func(): e.edit_name())
	owner.add_child(scroller)
	scroller.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroller.add_child(inspector)
	inspector.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	inspector.add_theme_constant_override("separation",5)
	for side in [0,1]:
		var grip=ColorRect.new()
		owner.add_child(grip)
		grip.color=Color("101011")
		grip.mouse_default_cursor_shape=Control.CURSOR_HSIZE
		grip.name="Grip"+str(side)
		grip.gui_input.connect(resize_panel.bind(side))

func layout():
	var y=42
	var bottom=e.size.y-e.timeline_height
	search.visible=e.LEFT>0
	tree.visible=e.LEFT>0
	scroller.visible=e.RIGHT>0
	search.position=Vector2(9,y+37)
	search.size=Vector2(maxi(120,e.LEFT-18),26)
	tree.position=Vector2(4,y+69)
	tree.size=Vector2(maxi(164,e.LEFT-8),bottom-tree.position.y-36)
	scroller.position=Vector2(e.size.x-e.RIGHT+10,y+42)
	scroller.size=Vector2(maxi(200,e.RIGHT-17),bottom-scroller.position.y-6)
	for side in [0,1]:
		var grip=e.get_node("Grip"+str(side))
		grip.visible=e.LEFT>0 if not side else e.RIGHT>0
		grip.position=Vector2(e.LEFT-2 if not side else e.size.x-e.RIGHT-2,y)
		grip.size=Vector2(5,bottom-y)

func resize_panel(event,side):
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		if side: e.right_pref=clampi(e.RIGHT-int(event.relative.x),232,mini(460,e.size.x-e.LEFT-400))
		else: e.left_pref=clampi(e.LEFT+int(event.relative.x),188,mini(440,e.size.x-e.RIGHT-400))
		e.layout(e.auto_fit)

func folded(item):
	if not building:
		collapsed[item.get_text(0)]=item.collapsed
		e.timeline.queue_redraw()

func chosen():
	if building: return
	var item=tree.get_selected()
	if item and item.get_metadata(0)!=null:
		e.timeline.detach()
		e.select(item.get_metadata(0))
		tree.release_focus()

func tree_input(event):
	if building or e.dialog_open or e.exporting: return
	if not event is InputEventMouseButton or not event.pressed: return
	var at=event.position
	if event.button_index==MOUSE_BUTTON_RIGHT:
		context(at)
		return
	if event.button_index!=MOUSE_BUTTON_LEFT: return
	var col=tree.get_button_id_at_position(at)
	if col not in [1,2]: return
	var item=tree.get_item_at_position(at)
	if item==null: return
	var i=item.get_metadata(0)
	if i==null: return
	tree.accept_event()
	if col==1: e.visibility(i)
	elif col==2: e.layer_value("locked",not e.r.layers[i].get("locked",false),i)
	tree.release_focus()

func context(at):
	var item=tree.get_item_at_position(at)
	if not item or item.get_metadata(0)==null: return
	var i=item.get_metadata(0)
	e.select(i)
	var l=e.r.layers[i]
	var menu=PopupMenu.new()
	menu.name="LayerActions"
	e.add_child(menu)
	var items=[
		["edit","重命名",e.edit_name],["copy","复制图层   Ctrl+D",e.duplicate_layer],
		["group","分组",e.edit_name.bind("group")],["layers","贴图库",e.variant_library],
		["transform","精确变换",e.transform_dialog],
		["eye","隐藏" if l.visible else "显示",e.visibility.bind(i)],
		["lock","解锁" if l.get("locked",false) else "锁定",e.layer_value.bind("locked",not l.get("locked",false),i)],
		["trash","删除图层",e.remove_layer],
		["layers","沿路径等分放点",e.Chains.path_dialog.bind(e)],
		["copy","从首锚点复制链",e.Chains.copy_dialog.bind(e,false)],
		["copy","从首锚点镜像链",e.Chains.copy_dialog.bind(e,true)],
		["layers","置顶",e.move_layer.bind(e.r.layers.size())],["layers","上移",e.move_layer.bind(1)],
		["layers","下移",e.move_layer.bind(-1)],["layers","置底",e.move_layer.bind(-e.r.layers.size())],
		["record","记录当前绘制顺序",e.LayerActions.key_order.bind(e,e.r.draw_order())],
		["layers","本帧恢复默认绘制顺序",e.LayerActions.key_order.bind(e,range(e.r.layers.size()))]]
	for action in items: menu.add_icon_item(Icons.get_icon(action[0]),action[1])
	if l.get("locked",false):
		for k in [0,2,3,4,7]: menu.set_item_disabled(k,true)
	menu.id_pressed.connect(func(k):items[k][2].call_deferred())
	menu.popup_hide.connect(menu.queue_free)
	menu.position=Vector2i(tree.get_screen_transform()*at)
	menu.popup()

func button(parent,title,action,on=false,icon="",icon_only=false):
	var b=Button.new()
	b.set_meta("command_title",title)
	b.tooltip_text=title
	b.text="" if icon_only else title
	if icon!="": b.icon=Icons.get_icon(icon,15)
	b.focus_mode=Control.FOCUS_NONE
	b.custom_minimum_size=Vector2(25,25)
	b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	b.toggle_mode=on
	b.button_pressed=on
	b.clip_text=true
	b.icon_alignment=HORIZONTAL_ALIGNMENT_CENTER if icon_only else HORIZONTAL_ALIGNMENT_LEFT
	b.pressed.connect(func():
		if not e.exporting and not e.dialog_open:
			action.call()
			stale=true)
	parent.add_child(b)
	return b

func icon_button(parent,id,title,fn,on=false):
	var b=button(parent,title,fn,on,id,true)
	b.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
	return b

func row():
	var box=HBoxContainer.new()
	box.add_theme_constant_override("separation",3)
	inspector.add_child(box)
	return box

func label(parent,title,color=Color("b3b3ba"),width=0):
	var node=Label.new()
	node.text=title
	node.tooltip_text=title
	node.clip_text=true
	node.add_theme_color_override("font_color",color)
	node.custom_minimum_size=Vector2(width,23)
	if not width: node.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	parent.add_child(node)
	return node

func section(title,tools=Callable()):
	var line=ColorRect.new()
	line.custom_minimum_size.y=1
	line.color=Color("303033")
	inspector.add_child(line)
	var open=not folded_sections.get(title,false)
	var h=row()
	var header=button(h,title,func():
		folded_sections[title]=open
		stale=true,false,"chevron" if open else "right")
	header.alignment=HORIZONTAL_ALIGNMENT_LEFT
	header.flat=true
	header.custom_minimum_size.y=21
	header.tooltip_text=("收起" if open else "展开")+title
	if tools.is_valid(): tools.call(h)
	return open

func field(title,value,action):
	var h=row()
	label(h,title,Color("a5a5ae"),74)
	var input=LineEdit.new()
	input.text=str(value)
	input.set_meta("numeric_label",title)
	input.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	input.select_all_on_focus=true
	input.alignment=HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(input)
	input.gui_input.connect(func(event):
		if not event is InputEventKey or not event.pressed: return
		if event.keycode==KEY_ESCAPE:
			input.accept_event()
			input.release_focus()
		elif event.keycode in [KEY_UP,KEY_DOWN] and input.text.is_valid_float():
			var step=10.0 if event.shift_pressed else 1.0
			input.text=str(snappedf(input.text.to_float()+(step if event.keycode==KEY_UP else -step),0.01))
			input.select_all()
			input.accept_event())
	input.focus_exited.connect(func(): input.text=str(value))
	input.text_submitted.connect(func(t):
		var valid=t.is_valid_float() and is_finite(t.to_float())
		if valid and not e.exporting and t.to_float()!=float(value): action.call(t)
		input.release_focus()
		stale=true)
	input.tooltip_text="↑ ↓ 调整数值 · Shift 加速 · Enter 确认 · Esc 取消"

func update():
	if prev_id!=e.stage.active or prev_layer!=e.stage.selected: stale=true
	if not stale: return
	stale=false
	building=true
	if prev_layer!=e.stage.selected: scroller.scroll_vertical=0
	prev_id=e.stage.active
	prev_layer=e.stage.selected
	var signature=[prev_layer,prev_id,search.text,e.r.draw_order()]
	for l in e.r.layers: signature.append([e.Relations.linked(l,prev_id),l.title,l.get("group",""),l.variant,l.assets[l.variant].thumbnail,l.visible,l.get("locked",false)])
	if signature!=tree_signature:
		tree_signature=signature
		rebuild_tree()
	for c in inspector.get_children():
		inspector.remove_child(c)
		c.queue_free()
	build_inspector()
	building=false

func rebuild_tree():
	tree.clear()
	var root=tree.create_item()
	var groups={}
	tree.order=e.r.draw_order()
	for j in e.r.draw_order(-1,true):
		var l=e.r.layers[j]
		var group=l.get("group","")
		if not search.text.is_empty() and not (group+" "+l.title).containsn(search.text): continue
		# Separate non-contiguous runs so folders never imply a false draw order.
		if not groups.has(group): groups.clear()
		if group!="" and not groups.has(group):
			var folder=tree.create_item(root)
			folder.set_text(0,group)
			folder.set_icon(0,Icons.get_icon("open"))
			folder.set_custom_color(0,Color("aaaac4"))
			folder.collapsed=collapsed.get(group,false) and search.text==""
			groups[group]=folder
		var item=tree.create_item(groups.get(group,root))
		item.set_metadata(0,j)
		var linked=e.Relations.linked(l,prev_id)
		item.set_text(0,("◆ " if linked else "")+l.title)
		item.set_icon(0,l.assets[l.variant].thumbnail)
		item.set_icon_max_width(0,21)
		item.set_custom_color(0,Color("e7e6ff") if j==prev_layer else (Color("cacacf") if l.visible else Color("797980")))
		item.set_tooltip_text(0,l.title.left(16)+"  ·  %d × %d"%[l.size.x,l.size.y]+"\n双击改名 · 右键更多\n拖动排序 · 自动记录时写入当前帧")
		var locked=l.get("locked",false)
		item.add_button(1,Icons.get_icon("eye" if l.visible else "hidden",15),1,false,"隐藏图层" if l.visible else "显示图层")
		item.add_button(2,Icons.get_icon("lock" if locked else "unlock",14),2,false,"解锁图层" if locked else "锁定图层")
		item.set_button_color(1,0,Color("aaaab4") if l.visible else Color("64646c"))
		item.set_button_color(2,0,Color("f6bc72") if locked else Color("67676e"))
		if j==prev_layer: item.select(0)
	if tree.get_selected(): tree.ensure_cursor_is_visible()

func build_inspector():
	var i=e.stage.selected
	if i<0:
		label(inspector,"拖入图片或点击导入")
		button(inspector,"导入图片",e.browse.bind("import"),false,"image")
		workspace()
		return
	var l=e.r.layers[i]
	var h=row()
	var thumb=TextureRect.new()
	thumb.texture=l.assets[l.variant].thumbnail
	h.add_child(thumb)
	label(h,l.title,Color("e5e5eb"))
	icon_button(h,"edit","重命名",e.edit_name)
	icon_button(h,"copy","复制",e.duplicate_layer)
	h=row()
	for idx in 3:
		button(h,["绑定","网格","效果"][idx],show_tab.bind(idx),tab==idx,["link","mesh","fx"][idx])
	if tab==0:
		if l.ids.is_empty() and not l.has("coords"):
			h=row()
			button(h,"辅助绑定",preload("../rigging/binding_dialog.gd").launch.bind(e),false,"pin")
			button(h,"拆分图层",preload("../project/split_dialog.gd").launch.bind(e),false,"layers")
		binding_panel(l)
	elif tab==1: mesh_panel(l,i)
	else: effects_panel(l)
	if section("变换",transform_tools.bind(l)):
		if l.ids.size()<=1:
			field("旋转  °",snappedf(l.get("turn",0.0),0.01),e.change_numeric.bind("turn"))
			field("缩放  %",snappedf(l.get("magnify",1.0)*100,0.01),e.change_numeric.bind("magnify"))
		field("透明度  %",roundi(l.get("opacity",1.0)*100),e.change_opacity)
	if section("贴图"):
		h=row()
		button(h,"%d / %d"%[l.variant+1,l.assets.size()],e.cycle,false,"texture").tooltip_text="切换到下一张贴图"
		icon_button(h,"layers","贴图库  ·  选择 / 替换 / 整理",e.variant_library)
		icon_button(h,"plus","＋ 添加贴图",e.browse.bind("variant"))
	workspace()

func transform_tools(h,l):
	if l.ids.size()<=1: icon_button(h,"rotate","R  ·  画布旋转与缩放",e.toggle_handles,e.stage.handles.visible)
	icon_button(h,"transform","精确变换  ·  位置 / 缩放 / 旋转",e.transform_dialog)

func show_tab(index):
	tab=index
	scroller.scroll_vertical=0
	stale=true

func mesh_panel(l,i):
	var h=row()
	button(h,"影响绘制",preload("../rigging/influence_dialog.gd").open.bind(e),false,"brush")
	button(h,"一体组件",preload("../rigging/component_dialog.gd").open.bind(e),false,"link")
	h=row()
	button(h,"生成网格",e.mesh_dialog,false,"mesh")
	icon_button(h,"pin","顶点",e.mesh_tool.bind(3),e.tool==3)
	icon_button(h,"brush","笔刷",e.mesh_tool.bind(4),e.tool==4)
	if l.has("weights"):
		h=row()
		button(h,"局部加密",e.mesh_tool.bind(5),e.tool==5,"mesh").tooltip_text="单击细分，拖框加密 · Esc 取消"
		label(h,"%d 顶点"%l.coords.size(),Color("aaaab4"),82)
		h=row()
		icon_button(h,"link","图层接缝与焊接",preload("../rigging/seam_dialog.gd").launch.bind(e))
		var channel=OptionButton.new()
		channel.name="MaterialChannel"
		channel.fit_to_longest_item=false
		channel.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		for text in e.MeshActions.LABELS: channel.add_item(text)
		channel.select(e.MeshActions.FIELDS.find(e.stage.paint_channel))
		channel.item_selected.connect(func(index):e.MeshActions.channel(e,index))
		h.add_child(channel)
		button(h,"重置",e.MeshActions.reset.bind(e))
		h=row()
		button(h,"平滑",e.smooth_weights)
		icon_button(h,"shield","防翻转",e.layer_value.bind("protect",not l.get("protect",false),i),l.get("protect",false))
		icon_button(h,"mirror","镜像",e.mirror_toggle,e.mirror)

func effects_panel(l):
	var h=row()
	button(h,"风力",e.toggle_wind,l.get("wind",false),"wind")
	button(h,"保存套装",e.skin_dialog,false,"save")
	var skins=e.r.skin_names()
	if not skins.is_empty():
		var skin=OptionButton.new()
		inspector.add_child(skin)
		skin.fit_to_longest_item=false
		skin.add_item("应用套装")
		for title in skins: skin.add_item(title)
		skin.item_selected.connect(func(k):
			if k>0 and not e.exporting: e.apply_skin(skins[k-1]))
	h=row()
	var options=OptionButton.new()
	options.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	options.fit_to_longest_item=false
	h.add_child(options)
	for name in e.r.Effects.types(): options.add_item(name)
	icon_button(h,"plus","添加效果",func(): e.add_effect(options.get_item_text(options.selected)))
	var stack=l.get("effects",[])
	for j in stack.size():
		h=row()
		var fx=stack[j]
		button(h,fx.id if fx.id in e.r.Effects.types() else "缺失",e.effect_form.bind(j))
		icon_button(h,"power","启用或停用",e.effect_action.bind(j,"toggle"),fx.enabled)
		icon_button(h,"up","上移效果",e.effect_action.bind(j,"up"))
		icon_button(h,"trash","删除效果",e.effect_action.bind(j,"remove"))

func pin_tool(h):
	var adding=e.tool==1
	var b=button(h,"返回拖动  V" if adding else "添加锚点  A",e.set_tool.bind(0 if adding else 1),adding,"cursor" if adding else "pin")
	b.custom_minimum_size.x=108

func binding_panel(l):
	var h=row()
	label(h,"形变",Color("aaaab4"),52)
	button(h,"刚性",e.set_soft.bind(false),not l.soft)
	button(h,"柔性",e.set_soft.bind(true),l.soft)
	if section("锚点",pin_tool):
		for k in l.ids:
			var a=e.r.points[k]
			h=row()
			var b=button(h,a.get("title","锚点 "+str(k+1)),e.focus_point.bind(k),k==e.stage.active,"fix" if e.r.anchored(k) else "pin")
			b.alignment=HORIZONTAL_ALIGNMENT_LEFT
			b.flat=k!=e.stage.active
			if k==e.stage.active: pin_actions(h,k)
		var id=e.stage.active
		if id>=0 and id not in l.ids:
			h=row()
			label(h,e.r.points[id].get("title","锚点 "+str(id+1)))
			pin_actions(h,id)
		if id>=0:
			var owners=range(e.r.layers.size()).filter(func(j):return e.Relations.linked(e.r.layers[j],id))
			h=row()
			label(h,"当前锚点 · "+e.r.points[id].get("title","锚点 "+str(id+1)),Color("bcbaff"))
			label(h,"关联 %d 层"%owners.size(),Color("bcbaff"),58)
			pin_properties(id)
			if owners.size()>1:
				h=row()
				var select=OptionButton.new()
				select.fit_to_longest_item=false
				select.size_flags_horizontal=Control.SIZE_EXPAND_FILL
				h.add_child(select)
				select.add_item("关联图层  ·  "+str(owners.size()))
				for j in owners: select.add_item(e.r.layers[j].title)
				select.item_selected.connect(func(k):
					if k>0: choose_owner(owners[k-1],id))
				if e.stage.selected in owners and id in l.ids and e.Bindings.owners(e.r,id).size()>1:
					icon_button(h,"split","拆为独立点",e.edit_binding.bind(true))
					icon_button(h,"unlink","仅解除本层",e.edit_binding.bind(false))
	h=row()
	label(h,"越界",Color("aaaab4"),48)
	for j in 3:
		var b=button(h,["限制","联动","拉伸"][j],e.set_mode.bind(j),e.r.mode==j)
		b.tooltip_text=["限制在可达范围内","超出范围时带动整个连通组","允许图层伸缩"][j]

func pin_actions(h,id):
	var a=e.r.points[id]
	icon_button(h,"edit","命名",e.edit_name.bind("point"))
	if a.fixed: icon_button(h,"fix","解除旧版固定",e.fix.bind(id),true)
	icon_button(h,"link","局部坐标 · 方向与继承",preload("../rigging/attachment.gd").show.bind(e),a.has("attachment"))
	icon_button(h,"settings","关节角度 / 方向 / 权重 / 滑轨",e.joint_dialog)
	icon_button(h,"trash","删除",e.remove_point)

func pin_properties(id):
	var a=e.r.points[id]
	var h=row()
	label(h,"上游",Color("aaaab4"),40)
	var menu=OptionButton.new()
	menu.name="ParentPin"
	menu.fit_to_longest_item=false
	menu.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	menu.tooltip_text="选择带动此点的锚点，保留当前偏移。不能选择自身或下游。"
	h.add_child(menu)
	var options=[-1]
	menu.add_item("无上游")
	for i in e.r.points.size():
		if not e.r.can_parent(id,i): continue
		options.append(i)
		menu.add_item("%d  %s"%[i+1,e.r.points[i].get("title","锚点")])
	menu.select(options.find(a.get("parent",-1)))
	menu.item_selected.connect(e.set_parent_pin.bind(options,id))
	h=row()
	var follow=button(h,"跟随",e.pin_option.bind(id,"follow"),a.get("follow",true))
	follow.tooltip_text="随上游一起平移。关闭后仍受图层长度约束。"
	button(h,"阻断",e.pin_option.bind(id,"block"),a.get("block",false)).tooltip_text="阻止下游反推，仍可主动拖动或跟随上游"
	button(h,"锁定",e.pin_option.bind(id,"locked"),a.get("locked",false)).tooltip_text="绝对锁定当前位置，忽略拖动、联动和动画"
	if a.has("parent") and not a.get("locked",false) and not a.fixed:
		var offset=a.p-e.r.points[a.parent].p
		for axis in 2:
			field("相对 "+["X","Y"][axis],snappedf(offset[axis],0.01),e.relative_offset.bind(id,axis))

func workspace():
	if e.stage.selected<0 and e.stage.active>=0:
		pin_actions(row(),e.stage.active)
		pin_properties(e.stage.active)

func choose_owner(index,id):
	e.select(index)
	e.focus_point(id)

func surface(hex_color,radius=4):
	var style=StyleBoxFlat.new()
	style.bg_color=Color(hex_color)
	style.set_corner_radius_all(radius)
	style.content_margin_left=5
	style.content_margin_right=5
	style.content_margin_top=3
	style.content_margin_bottom=3
	return style

func style_theme(theme):
	for type in ["Button","OptionButton"]:
		for state in ["normal","hover","pressed","hover_pressed","disabled"]:
			var color={"normal":"252528","hover":"343438","pressed":"383750","hover_pressed":"474662","disabled":"1d1d20"}[state]
			theme.set_stylebox(state,type,surface(color))
		for key in ["font","icon"]:
			theme.set_color(key+"_color",type,Color("c6c6ce"))
			theme.set_color(key+"_pressed_color",type,Color("c4c4ff"))
			theme.set_color(key+"_hover_pressed_color",type,Color("dfdeff"))
			theme.set_color(key+"_hover_color",type,Color.WHITE)
		theme.set_constant("h_separation",type,4)
	for state in ["selected","selected_focus"]: theme.set_stylebox(state,"Tree",surface("333247"))
	theme.set_stylebox("hovered","Tree",surface("27272a"))
	theme.set_stylebox("panel","Tree",surface("19191b",0))
	theme.set_stylebox("normal","LineEdit",surface("101012"))
	theme.set_color("font_color","LineEdit",Color("dfdfe4"))
	theme.set_color("font_placeholder_color","LineEdit",Color("87878f"))
	theme.set_color("caret_color","LineEdit",Color("bcbbff"))
	var focus=surface("101012")
	focus.set_border_width_all(1)
	focus.border_color=Color("8c8be0")
	theme.set_stylebox("focus","LineEdit",focus)
	theme.set_stylebox("panel","PopupMenu",surface("212124"))
	theme.set_stylebox("hover","PopupMenu",surface("383750"))
	theme.set_constant("v_separation","PopupMenu",8)
	theme.set_stylebox("panel","AcceptDialog",surface("1c1c1f",6))
	for state in ["embedded_border","embedded_unfocused_border"]:
		var border=surface("212124",6)
		border.expand_margin_top=31
		border.expand_margin_left=5
		border.expand_margin_right=5
		border.expand_margin_bottom=5
		theme.set_stylebox(state,"Window",border)
	theme.set_color("title_color","Window",Color("e0e0e5"))
	theme.set_stylebox("panel","ItemList",surface("141415"))
	theme.set_stylebox("selected","ItemList",surface("34334c"))
	theme.set_stylebox("selected_focus","ItemList",surface("3b3957"))
	theme.set_stylebox("panel","TooltipPanel",surface("36363c"))
	theme.set_color("font_color","TooltipLabel",Color("f4f4f7"))
	theme.set_font_size("font_size","TooltipLabel",12)
