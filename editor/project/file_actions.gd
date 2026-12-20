extends RefCounted

static func import_files(host,paths):
	if host.exporting or host.dialog_open or host.dragging!="": return
	if paths.size()==1 and paths[0].to_lower().ends_with(".anchor.json"):
		host.request_open(paths[0])
		return
	var count=0
	var notices=[]
	for path in paths:
		if path.get_extension().to_lower()=="psd":
			var n=host.import_psd(path,notices)
			count+=n
			continue
		if path.get_extension().to_lower() not in ["png","jpg","jpeg","webp"]: continue
		var img=Image.load_from_file(path)
		if img==null or img.is_empty(): continue
		if count==0: host.remember()
		var dims=Vector2(img.get_size())
		dims*=minf(1,400/maxf(dims.x,dims.y))
		var l=host.r.layer(path.get_file().get_basename(),img,-dims*0.5-host.stage.pan/host.stage.zoom,[],true)
		l.size=dims
		count+=1
	if count:
		host.fit_keys()
		host.select(host.r.layers.size()-1)
		host.tool=0
		host.refresh("已导入 %d 层，先拖动摆放，再按 A 放置锚点"%count)
	else: host.refresh("没有可读取的 PNG、JPG、WebP 或 PSD 图片")
	if not notices.is_empty(): host.refresh(" · ".join(notices))

static func browse(host,kind):
	host.playing=false
	host.dialog_open=true
	var d=FileDialog.new()
	host.add_child(d)
	d.access=FileDialog.ACCESS_FILESYSTEM
	d.file_mode={"audio":FileDialog.FILE_MODE_OPEN_FILE,"save":FileDialog.FILE_MODE_SAVE_FILE,"open":FileDialog.FILE_MODE_OPEN_FILE,"import":FileDialog.FILE_MODE_OPEN_FILES,"replace":FileDialog.FILE_MODE_OPEN_FILE,"variant":FileDialog.FILE_MODE_OPEN_FILE,"sequence":FileDialog.FILE_MODE_OPEN_DIR}[kind]
	if kind in ["save","open"]:
		d.filters=PackedStringArray(["*.json ; Anchor"])
		if kind=="save":
			if host.session.path!="": d.current_path=ProjectSettings.globalize_path(host.session.path)
			else: d.current_file="character.anchor.json"
	elif kind=="audio": d.filters=PackedStringArray(["*.mp3 ; MP3"])
	elif kind=="import": d.filters=PackedStringArray(["*.png,*.jpg,*.jpeg,*.webp,*.psd ; Images and PSD"])
	elif kind!="sequence": d.filters=PackedStringArray(["*.png,*.jpg,*.jpeg,*.webp ; Images"])
	d.title={"audio":"选择片段参考音频（MP3）","save":"保存工程","open":"打开工程","import":"导入图层","replace":"替换此贴图的全部引用","variant":"添加贴图","sequence":"选择序列输出目录"}[kind]
	d.canceled.connect(func():
		host.save_next=Callable()
		host.close_dialog(d))
	d.files_selected.connect(func(paths):
		host.close_dialog(d)
		host.import_files(paths))
	if kind not in ["import","sequence"]:
		d.file_selected.connect(func(path):
			host.close_dialog(d)
			if kind=="open": host.request_open(path)
			else: host.file_action(kind,path))
	d.dir_selected.connect(func(path):
		host.close_dialog(d)
		host.export_frames(path))
	d.popup_centered_ratio(0.7)

static func file_action(host,kind,path):
	if kind=="audio":
		var sound=AudioStreamMP3.load_from_file(path)
		if not sound or sound.get_length()<=0:
			host.refresh("音频无法读取")
			return
		host.remember()
		host.r.clips[host.r.current].guide=Marshalls.raw_to_base64(sound.data)
		host.refresh("已嵌入参考音频 · 空格试听，Shift+Delete 移除，可随 MP4 导出")
	elif kind=="save":
		if not path.ends_with(".json"): path+=".anchor.json"
		host.r.cursor=host.frame
		var after=host.save_next
		host.save_next=Callable()
		if not host.session.save(host.r,path):
			host.refresh(host.session.error)
			return
		host.reference.persist(path)
		host.Welcome.add(path)
		host.refresh("已保存 "+path)
		if after.is_valid(): after.call_deferred()
	elif kind=="open":
		var next=host.Doc.decode(FileAccess.get_file_as_string(path))
		if next==null:
			host.refresh("无法读取此工程，当前内容已保留")
			return
		host.reset_doc(next,path)
	elif kind in ["variant","replace"] and host.stage.selected>=0:
		var img=Image.load_from_file(path)
		if img==null or img.is_empty():
			host.refresh("图片无法读取，原贴图已保留")
			return
		var l=host.r.layers[host.stage.selected]
		if kind=="replace" and (host.replace_slot<0 or host.replace_slot>=l.assets.size()): return
		if l.get("locked",false):
			host.refresh("请先解锁图层")
			return
		host.remember()
		host.Variants.ensure_labels(l)
		if kind=="replace":
			l.assets[host.replace_slot]=host.r.asset(img)
			host.refresh("已原位替换 "+host.Variants.label(l,host.replace_slot)+"，保留动画和绑定")
			host.replace_slot=-1
			return
		l.asset_names.append(path.get_file().get_basename())
		l.assets.append(host.r.asset(img))
		l.variant=l.assets.size()-1
		if host.auto_key and host.animating: host.record_property('variant')
		host.refresh("已添加贴图，按原图尺寸对齐")

static func autosave(host):
	host.timer=0
	if not host.dirty: return
	if host.session.autosave(host.r):
		host.recovery_time=Time.get_time_string_from_system().left(5)
		host.queue_redraw()
	else: host.refresh(host.session.error)

static func recover(host):
	var entries=host.session.recovery_entries()
	for entry in entries:
		var recovered=host.session.read_recovery(entry.file)
		if recovered:
			host.reset_doc(recovered,"",true)
			return
	host.refresh("暂无可用的恢复副本")

static func recovery_dialog(host):
	var entries=host.session.recovery_entries()
	if entries.is_empty():
		host.refresh("暂无自动恢复副本")
		return
	host.playing=false
	host.dialog_open=true
	var d=ConfirmationDialog.new()
	d.title="恢复副本 · 以未命名工程打开"
	d.ok_button_text="打开副本"
	d.cancel_button_text="取消"
	host.add_child(d)
	var list=ItemList.new()
	d.add_child(list)
	for entry in entries:
		var local_time=entry.time+Time.get_time_zone_from_system().bias*60
		var label=Time.get_datetime_string_from_unix_time(int(local_time),true)
		list.add_item(label+"    "+str(entry.source))
	list.select(0)
	d.canceled.connect(host.close_dialog.bind(d))
	d.confirmed.connect(func():
		var selected=list.get_selected_items()
		host.close_dialog(d)
		if selected.is_empty(): return
		var recovered=host.session.read_recovery(entries[selected[0]].file)
		if not recovered:
			host.refresh("此副本无法读取，原工程已保留")
			return
		host.confirm_change(func(): host.reset_doc(recovered,"",true)))
	d.popup_centered(Vector2i(520,360))

static func save_project(host,save_as=false):
	host.playing=false
	if save_as or host.session.path.is_empty():
		host.browse("save")
	else:
		host.file_action("save",host.session.path)

static func request_open(host,path):
	var next=host.Doc.decode(FileAccess.get_file_as_string(path))
	if not next:
		host.refresh("无法读取此工程，当前内容已保留")
		return
	host.confirm_change(func(): host.reset_doc(next,path))

static func confirm_change(host,action):
	if not host.dirty:
		action.call()
		return
	host.playing=false
	host.dialog_open=true
	var d=ConfirmationDialog.new()
	host.add_child(d)
	d.title="工程有未保存的更改"
	d.dialog_text="离开前要保存当前工程吗？"
	d.ok_button_text="保存并继续"
	d.cancel_button_text="返回编辑"
	d.add_button("放弃更改",true,"discard")
	d.canceled.connect(host.close_dialog.bind(d))
	d.custom_action.connect(func(code):
		if code=="discard":
			host.close_dialog(d)
			action.call_deferred())
	d.confirmed.connect(func():
		host.close_dialog(d)
		host.save_next=action
		host.save_project.call_deferred())
	d.popup_centered(Vector2i(440,155))

static func import_psd(host,path,notices):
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
		if count==0: host.remember()
		var pos=(Vector2(item.x,item.y)-dims/2)*factor-host.stage.pan/host.stage.zoom
		var l=host.r.layer(item.title,img,pos,[],true)
		l.size*=factor
		l.group=item.group
		l.visible=item.visible
		l.opacity=item.opacity
		count+=1
	if not data.warnings.is_empty(): notices.append("PSD 有 %d 项特殊层或蒙版未还原，请检查外观"%data.warnings.size())
	return count
