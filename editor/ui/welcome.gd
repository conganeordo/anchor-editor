extends RefCounted
## Per-user history is not stored in project files or distributed examples.
const HISTORY="user://recent-projects.json"
const MAX_RECENT=10

static func recent():
	var paths=[]
	if not FileAccess.file_exists(HISTORY): return paths
	var list=JSON.parse_string(FileAccess.get_file_as_string(HISTORY))
	if list is Array:
		for p in list:
			if p is String and p.is_absolute_path() and FileAccess.file_exists(p) and not paths.has(p): paths.append(p)
			if paths.size()>=MAX_RECENT: break
	return paths

static func save(paths):
	var out=FileAccess.open(HISTORY,FileAccess.WRITE)
	if out:
		out.store_string(JSON.stringify(paths))
		out.close()

static func add(file):
	if file.is_empty() or not FileAccess.file_exists(file): return
	var path=ProjectSettings.globalize_path(file).simplify_path()
	var paths=recent()
	paths=paths.filter(func(p):return p.nocasecmp_to(path)!=0)
	paths.push_front(path)
	save(paths.slice(0,MAX_RECENT))

static func show(e):
	if e.dialog_open or e.exporting: return
	e.playing=false
	e.dialog_open=true
	var d=AcceptDialog.new()
	e.add_child(d)
	d.name="QuickStart"
	d.title="Anchor · 快速上手与最近工程"
	d.ok_button_text="返回编辑"
	d.confirmed.connect(e.close_dialog.bind(d))
	d.canceled.connect(e.close_dialog.bind(d))
	var body=VBoxContainer.new()
	body.add_theme_constant_override("separation",12)
	d.add_child(body)
	var guide=RichTextLabel.new()
	guide.bbcode_enabled=true
	guide.custom_minimum_size=Vector2(585,232)
	guide.size_flags_vertical=Control.SIZE_EXPAND_FILL
	guide.text="""[color=#b6b6ff]01    准备素材[/color]    Ctrl+N 新建，拖入多张透明图片。摆放模式下拖动对齐。
[color=#b6b6ff]02    连接图层[/color]    选图层，按 A 放点。换一层后点已有锚点即可共享。
[color=#b6b6ff]03    拖动试试[/color]    右键绝对锁定。绑定页可设置上游、跟随与阻断。按 V 拖动。
[color=#b6b6ff]04    记录动作[/color]    先点时间尺再拖动，按 K 记录后再换帧。空格播放或暂停。
[color=#b6b6ff]05    换图与导出[/color]    贴图库选择图片。先在导出设置取景，再点右上角导出图标。
[color=#b6b6ff]工作区[/color]    Ctrl+P 查找命令   Ctrl+F 搜索图层   Tab 隐藏或恢复侧栏

[color=#b6b6bf]画布[/color]    中键平移   滚轮缩放   Shift 拖框多选   M 网格   R 旋转与缩放
[color=#b6b6bf]时间轴[/color]    拖框多选   Ctrl 拖动复制   Ctrl 滚轮缩放   Shift 滚轮平移
[color=#b6b6bf]文件[/color]    Ctrl+O 打开   Ctrl+S 保存   Ctrl+Shift+S 另存   Ctrl+Z / Y 撤销与重做"""
	body.add_child(guide)
	var heading=Label.new()
	heading.text="最近工程  ·  双击打开"
	body.add_child(heading)
	var paths=recent()
	var list=ItemList.new()
	body.add_child(list)
	list.custom_minimum_size.y=145
	list.auto_height=false
	for path in paths:
		list.add_item(path.get_file()+"      "+path.get_base_dir())
		list.set_item_tooltip(list.item_count-1,path)
	if paths.is_empty():
		list.add_item("保存或打开工程后，这里会显示最近的文件")
		list.set_item_disabled(0,true)
	var row=HBoxContainer.new()
	body.add_child(row)
	var open=func(i):
		if i<0 or i>=paths.size(): return
		e.close_dialog(d)
		e.request_open.call_deferred(paths[i])
	list.item_activated.connect(open)
	var apply=Button.new()
	apply.text="打开所选工程"
	apply.disabled=paths.is_empty()
	apply.pressed.connect(func():
		if not list.get_selected_items().is_empty(): open.call(list.get_selected_items()[0]))
	if not paths.is_empty(): list.select(0)
	row.add_child(apply)
	for b in ["浏览…","自动恢复","清空记录"]:
		var item=Button.new()
		item.text=b
		row.add_child(item)
		item.pressed.connect(func():
			e.close_dialog(d)
			if b=="浏览…": e.browse.call_deferred("open")
			elif b=="自动恢复": e.recovery_dialog.call_deferred()
			else:
				save([])
				e.refresh("最近工程记录已清空，原文件已保留"))
	d.popup_centered(Vector2i(650,530))
