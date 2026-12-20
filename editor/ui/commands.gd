extends AcceptDialog
const Icons=preload("res://editor/ui/icons.gd")
var search=LineEdit.new()
var results=ItemList.new()
var entries=[]
var matches=[]
var editor:WeakRef

func open(e):
	editor=weakref(e)
	name="CommandPalette"
	title="查找命令"
	ok_button_text="运行"
	for id in e.chrome.buttons:
		var item=e.chrome.buttons[id]
		if item.enabled and id not in ["commands","more"]:
			entries.append([item.icon if item.icon!="" else "export",item.tip,item.call])
	entries.append_array(e.file_actions())
	entries.append(["curve","时间轴 · 从姿势提取所选锚点的位置轨道",preload("../animation/rhythm.gd").extract.bind(e)])
	entries.append(["search","导出 · 动画质量体检",preload("../export/quality_dialog.gd").open.bind(e)])
	entries.append(["curve","时间轴 · 批量错峰与速度曲线",preload("../animation/rhythm.gd").open.bind(e)])
	entries.append(["fx","二次运动 · 选中锚点组或图层",preload("../animation/secondary.gd").open.bind(e)])
	entries.append(["link","网格 · 连接体检",preload("../rigging/interface_check.gd").open.bind(e)])
	entries.append(["link","网格 · 形变锚点 / 连续弯曲 / 动态裁切",preload("../rigging/surface_dialog.gd").open.bind(e)])
	entries.append(["link","网格 · 图层接缝与焊接",preload("../rigging/seam_dialog.gd").launch.bind(e)])
	entries.append(["link","锚点 · 局部坐标与旋转继承",preload("../rigging/attachment.gd").show.bind(e)])
	entries.append(["texture","参考图 · 对齐与轮廓   F3",e.reference.settings])
	entries.append(["fit","显示或隐藏参考图   F2",e.reference.toggle])
	preload("res://editor/animation/author.gd").register(entries,e)
	entries.append(["search","搜索图层或组   Ctrl+F",e.find_layer])
	for item in e.timeline.buttons:
		entries.append([item[3] if item[3]!="clip" else "animate","时间轴   "+item[2],item[1]])
	entries.append(["fit","切换专注模式   Tab",e.focus_mode])
	if e.stage.selected>=0:
		entries.append_array([
			["edit","图层   重命名",e.edit_name],
			["texture","图层   贴图库 · 选择、替换、排序",e.variant_library],
			["plus","图层   添加贴图",e.browse.bind("variant")],
			["transform","图层   精确变换",e.transform_dialog],
			["link","属性   绑定锚点",show_panel.bind(0)],
			["mesh","属性   网格与权重",show_panel.bind(1)],
			["fx","属性   效果堆栈与套装",show_panel.bind(2)]])
	if e.stage.active>=0: entries.append(["settings","锚点   关节角度、质量、权重与滑轨",e.joint_dialog])
	var body=VBoxContainer.new()
	body.add_theme_constant_override("separation",7)
	add_child(body)
	search.placeholder_text="输入操作名称或快捷键…"
	search.custom_minimum_size=Vector2(440,32)
	search.right_icon=Icons.get_icon("search")
	search.text_changed.connect(filter_items)
	search.gui_input.connect(on_key)
	body.add_child(search)
	results.size_flags_vertical=Control.SIZE_EXPAND_FILL
	results.custom_minimum_size.y=252
	results.add_theme_constant_override("v_separation",7)
	results.item_activated.connect(activate)
	body.add_child(results)
	canceled.connect(e.close_dialog.bind(self))
	confirmed.connect(run_selected)
	filter_items("")
	popup_centered(Vector2i(500,366))
	search.grab_focus()

func show_panel(tab):
	var e=editor.get_ref()
	if e.right_hidden: e.toggle_side(1)
	e.panels.show_tab(tab)

func filter_items(query):
	results.clear()
	matches.clear()
	var words=Array(query.strip_edges().split(" ",false))
	for entry in entries:
		if not words.all(func(word):return entry[1].containsn(word)): continue
		matches.append(entry)
		results.add_item("  "+entry[1],Icons.get_icon(entry[0]))
	get_ok_button().disabled=matches.is_empty()
	if not matches.is_empty(): results.select(0)
	else:
		results.add_item("没有找到匹配的命令")
		results.set_item_disabled(0,true)

func on_key(event):
	if not event is InputEventKey or not event.pressed: return
	if event.keycode in [KEY_ENTER,KEY_KP_ENTER]:
		search.accept_event()
		run_selected()
	if event.keycode in [KEY_DOWN,KEY_UP] and not matches.is_empty():
		var at=results.get_selected_items()[0]
		results.select(posmod(at+(1 if event.keycode==KEY_DOWN else -1),matches.size()))
		results.ensure_current_is_visible()
		search.accept_event()

func run_selected():
	if not results.get_selected_items().is_empty(): activate(results.get_selected_items()[0])

func activate(i):
	if i<0 or i>=matches.size(): return
	var e=editor.get_ref()
	# Panel actions must run before this window is freed.
	if matches[i][2].get_object()==self:
		matches[i][2].call()
	else: matches[i][2].call_deferred()
	e.close_dialog(self)
