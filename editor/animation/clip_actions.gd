extends RefCounted

static func switch_clip(host,title,t=0):
	host.playing=false
	host.guide.stop()
	host.guide_id=""
	host.r.current=title
	host.timeline.reset()
	host.channel="pose"
	host.animating=true
	host.seek(t)

static func clip_menu(host,creating=false):
	host.playing=false
	var menu=PopupMenu.new()
	menu.name="ClipMenu"
	host.add_child(menu)
	var titles=host.r.clips.keys()
	if not creating:
		for i in titles.size():
			menu.add_radio_check_item(titles[i],i)
			menu.set_item_checked(i,titles[i]==host.r.current)
		menu.add_separator()
	var n=titles.size()
	menu.add_item("新建空白片段",n)
	menu.add_item("复制当前片段",n+1)
	menu.add_item("从当前帧派生…",n+5)
	if not creating:
		menu.add_item("重命名当前片段",n+2)
		menu.add_item("等比变速…",n+3)
		menu.add_item("删除当前片段…",n+4)
		menu.set_item_disabled(menu.item_count-1,n==1)
		menu.add_separator()
		menu.add_item("检查循环首尾…",n+6)
		menu.add_item("预览片段过渡…",n+7)
		menu.add_item("精简关键帧…",n+8)
		menu.add_item("整体位移…",n+9)
	menu.id_pressed.connect(func(index):
		if index<n: host.switch_clip(titles[index])
		else: host.manage_clip.call_deferred(index-n))
	menu.popup_hide.connect(menu.queue_free)
	var loc=host.get_screen_transform()*Vector2(407 if creating else 284,host.size.y-host.timeline_height+34)
	menu.position=Vector2i(loc)
	menu.popup()

static func new_clip(host):
	host.clip_menu(true)

static func manage_clip(host,index):
	if index==9:
		preload("res://editor/animation/travel_dialog.gd").open(host)
		return
	if index==8:
		preload("res://editor/animation/simplify.gd").dialog(host)
		return
	if index==5:
		host.form("从第 %d 帧派生"%host.frame,{"片段名":host.Clips.suggested(host.r)},func(values):
			var title=values[0].strip_edges()
			var error=host.Clips.name_error(host.r,title)
			if error!="":
				host.refresh(error)
				return
			host.remember()
			host.Clips.derive(host.r,title)
			host.switch_clip(title))
		return
	if index==6:
		var changes=host.Clips.differences(host.r)
		if changes.is_empty():
			host.refresh("首尾姿势与图层属性一致")
			return
		var dialog=ConfirmationDialog.new()
		dialog.title="循环检查 · 第 0 帧与第 %d 帧"%host.r.duration
		var detail=ItemList.new()
		detail.tooltip_text="双击定位到对应锚点或图层"
		for row in changes: detail.add_item(row[2])
		detail.item_activated.connect(func(index_in_list):
			var item=changes[index_in_list]
			host.close_dialog(dialog)
			if item[0]=="pin": host.focus_point(item[1])
			else: host.select(item[1]))
		detail.custom_minimum_size=Vector2(400,230)
		dialog.add_child(detail)
		dialog.ok_button_text="把首帧同步到末帧"
		dialog.cancel_button_text="关闭"
		host.add_child(dialog)
		host.dialog_open=true
		dialog.canceled.connect(host.close_dialog.bind(dialog))
		dialog.confirmed.connect(func():
			host.close_dialog(dialog)
			host.remember()
			host.Clips.close_loop(host.r)
			host.seek(host.frame))
		dialog.popup_centered()
		return
	if index==7:
		preload("res://editor/animation/transition_preview.gd").open(host)
		return
	if index==3:
		host.clip_settings(true)
		return
	if index==4:
		if host.r.clips.size()<2: return
		var d=ConfirmationDialog.new()
		d.title="删除片段"
		d.dialog_text="删除「"+host.r.current+"」及其所有关键帧、事件和参考音频？"
		d.ok_button_text="删除"
		d.cancel_button_text="取消"
		host.dialog_open=true
		host.add_child(d)
		d.canceled.connect(host.close_dialog.bind(d))
		d.confirmed.connect(func():
			host.close_dialog(d)
			host.remember()
			host.Clips.remove(host.r)
			host.switch_clip(host.r.current)
			host.refresh("已删除片段，可用 Ctrl+Z 撤销"))
		d.popup_centered()
		return
	var initial=host.r.current if index==2 else host.Clips.suggested(host.r)
	host.form(["从基础姿势新建片段","复制当前片段","重命名片段"][index],{"片段名":initial},func(v):
		var title=v[0].strip_edges()
		if index==2 and title==host.r.current: return
		var error=host.Clips.name_error(host.r,title)
		if error!="":
			host.refresh(error)
			return
		host.remember()
		if index==2: host.Clips.rename(host.r,title)
		else: host.Clips.create(host.r,title,index==1)
		host.switch_clip(title,host.frame if index==2 else 0)
		host.refresh("当前片段 · "+title))

static func next_clip(host):
	var titles=host.r.clips.keys()
	host.switch_clip(titles[(titles.find(host.r.current)+1)%titles.size()])

static func clip_settings(host,scale_keys=false):
	var title="等比缩放关键帧与事件" if scale_keys else "修改时长 · 保持关键帧位置"
	if host.r.clips[host.r.current].has("guide"): title+="（音频保持原速）"
	host.form(title,{"结束帧":host.LAST,"帧率":host.r.fps},func(v):
		if not v.all(func(t):return t.is_valid_int()):
			host.refresh("帧数和帧率必须为整数")
			return
		host.retime(v[0].to_int(),v[1].to_int(),scale_keys))

static func retime(host,length,fps,scale_keys):
	if host.r.duration==length and host.r.fps==fps: return
	var change=host.Clips.plan(host.r,length,fps,scale_keys)
	if change.has("error"):
		host.refresh(change.error)
		return
	var next=host.frame*length/float(host.r.duration) if scale_keys else host.frame
	host.remember()
	host.Clips.apply(host.r,change)
	host.switch_clip(host.r.current,next)
	host.refresh("已等比调整片段和导出范围" if scale_keys else "已调整时长与帧率")

static func add_event(host):
	var events=host.r.clips[host.r.current].events
	var time=int(round(host.frame))
	var title=""
	for ev in events:
		if ev.t==time: title=ev.name
	host.form("事件 · 第 %d 帧"%time,{"名称（留空删除）":title},func(v):
		host.remember()
		for ev in events.duplicate():
			if ev.t==time: events.erase(ev)
		if not v[0].is_empty(): events.append({"t":time,"name":v[0]})
		host.refresh())
