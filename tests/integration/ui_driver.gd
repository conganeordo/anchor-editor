extends SceneTree
## Dispatch through the viewport. This catches focus, hit testing, dialog,
## native-control and coordinate errors that method-only tests cannot see.

var editor
var failures=[]
var last=Vector2.ZERO
var output:String
var visual=false
var phase="start"
var trace_file:FileAccess
var step_id=0

func _initialize():
	visual=DisplayServer.get_name()!="headless"
	output=ProjectSettings.globalize_path("res://.local/workflow")
	call_deferred("run")

func expect(ok,what):
	record_step("assert",{"check":what},-1,"ok" if ok else "failed")
	if not ok:
		if trace_file and failures.is_empty():save_evidence("failure-"+str(step_id))
		failures.append(what)
		print("FAIL ",phase," / ",what)

func settle():
	await process_frame
	await process_frame
	await process_frame

func screenshot(label):
	if visual:
		await RenderingServer.frame_post_draw
		save_evidence(label)

func send_mouse(at,pressed,which=MOUSE_BUTTON_LEFT,view=root,ctrl=false):
	var e=InputEventMouseButton.new()
	e.position=at
	e.global_position=at
	e.pressed=pressed
	e.ctrl_pressed=ctrl
	e.button_index=which
	e.button_mask=MOUSE_BUTTON_MASK_LEFT if pressed and which==MOUSE_BUTTON_LEFT else 0
	view.push_input(e,true)
	last=at

func move(at,dragging=false,view=root):
	var e=InputEventMouseMotion.new()
	e.relative=at-last
	e.position=at
	e.global_position=at
	e.button_mask=MOUSE_BUTTON_MASK_LEFT if dragging else 0
	view.push_input(e,true)
	last=at

func click_in(view,at,which=MOUSE_BUTTON_LEFT,ctrl=false):
	var started=Time.get_ticks_msec()
	move(at,false,view)
	send_mouse(at,true,which,view,ctrl)
	send_mouse(at,false,which,view,ctrl)
	await settle()
	record_step("click",{"at":[at.x,at.y],"button":which,"ctrl":ctrl},started)

func click(at,which=MOUSE_BUTTON_LEFT):
	await click_in(root,at,which)

func key(code,ctrl=false):
	var started=Time.get_ticks_msec()
	send_key_to(root,code,ctrl)
	await settle()
	record_step("key",{"code":OS.get_keycode_string(code),"ctrl":ctrl},started)

func design(x,y):
	var s=editor.stage
	return s.position+s.center()+(Vector2(x,y)-Vector2(200,200))*s.zoom

func drag(start,finish):
	var started=Time.get_ticks_msec()
	move(start)
	send_mouse(start,true)
	for j in range(1,11):
		move(start.lerp(finish,j/10.0),true)
		await process_frame
	send_mouse(finish,false)
	await settle()
	record_step("drag",{"from":[start.x,start.y],"to":[finish.x,finish.y]},started)

func layer_position(i):
	var tree=editor.panels.tree
	var item=tree.get_root().get_first_child()
	while item:
		if item.get_metadata(0)==i:
			return tree.global_position+tree.get_item_area_rect(item,0).get_center()
		item=item.get_next()
	return Vector2.ZERO

func choose_layer(i):
	var tree=editor.panels.tree
	var item=tree.get_root().get_first_child()
	while item!=null:
		if item.get_metadata(0)==i:
			tree.scroll_to_item(item)
			await settle()
			var rect=tree.get_item_area_rect(item,0)
			await click(tree.global_position+rect.get_center())
			expect(editor.stage.selected==i,"select layer "+str(i))
			return
		item=item.get_next()
	expect(false,"missing layer "+str(i))

func button(title):
	for b in editor.panels.inspector.find_children("*","Button",true,false):
		if b.get_meta("command_title",b.text)==title:
			editor.panels.scroller.ensure_control_visible(b)
			await settle()
			var issue=await click_control(b,title)
			expect(issue.is_empty(),title+" "+issue)
			return
	expect(false,"missing inspector button "+title)

func file_dialog():
	for node in editor.get_children():
		if node is FileDialog and node.visible: return node
	return null

func send_key_to(view,code,ctrl=false,unicode=0):
	for down in [true,false]:
		var ev=InputEventKey.new()
		ev.keycode=code
		ev.physical_keycode=code
		ev.pressed=down
		ev.ctrl_pressed=ctrl
		if down: ev.unicode=unicode
		view.push_input(ev,true)

# Embedded windows receive pointer events through the outer viewport so
# hover, clipping and grabbing follow the same route as a desktop click.
func window_click(window,at,ctrl=false):
	var view=root if window.is_embedded() else window
	var pos=Vector2(window.position)+at if window.is_embedded() else at
	await click_in(view,pos,MOUSE_BUTTON_LEFT,ctrl)

func type_into(field,value):
	var started=Time.get_ticks_msec()
	var view=field.get_viewport()
	await window_click(view,field.get_global_rect().get_center())
	if view.gui_get_focus_owner()!=field: return false
	send_key_to(view,KEY_A,true)
	for c in value:
		send_key_to(view,KEY_NONE,false,c.unicode_at(0))
	await settle()
	record_step("type",{"value":value},started,"ok" if field.text==value else "mismatch")
	return field.text==value

func pick_path(path,files=[]):
	record_step("picker",{"path":path,"files":files})
	var picker=file_dialog()
	if not picker: return false
	# Headless displays report a 64x64 screen even after the host is resized.
	if not visual:
		picker.size=Vector2i(Vector2(root.size)*0.7)
		picker.position=(root.size-picker.size)/2
		await settle()
	var folder=path if picker.file_mode==FileDialog.FILE_MODE_OPEN_DIR else path.get_base_dir()
	var field=picker.get_line_edit()
	var address=null
	for n in picker.find_children("*","LineEdit",true,false):
		if n!=field and n.is_visible_in_tree() and (address==null or n.global_position.y<address.global_position.y):
			address=n
	if not address: return false
	var typed=folder
	if OS.get_name()=="Windows" and address.text.begins_with("/") and folder.left(2)==picker.current_dir.left(2):
		typed=folder.substr(2)
	if not await type_into(address,typed): return false
	await key(KEY_ENTER)
	if picker.current_dir.simplify_path()!=folder.simplify_path(): return false
	if picker.file_mode==FileDialog.FILE_MODE_OPEN_FILES:
		for index in files.size():
			if not await select_file(picker,files[index].get_file(),index>0):return false
	elif picker.file_mode==FileDialog.FILE_MODE_OPEN_FILE:
		if not await select_file(picker,path.get_file(),false):return false
	elif picker.file_mode==FileDialog.FILE_MODE_SAVE_FILE:
		if not await type_into(field,path.get_file()):return false
	var ok=picker.get_ok_button()
	if ok.disabled: return false
	await window_click(picker,ok.get_global_rect().get_center())
	if is_instance_valid(picker) and picker.visible and picker.file_mode==FileDialog.FILE_MODE_SAVE_FILE:
		for confirm in picker.find_children("*","ConfirmationDialog",true,false):
			if confirm.visible:
				await key(KEY_ENTER)
				break
	return await wait_until(func():return file_dialog()==null,"close file picker")

func select_file(picker,filename,add):
	for list in picker.find_children("*","ItemList",true,false):
		if not list.is_visible_in_tree():continue
		for i in list.item_count:
			if list.get_item_text(i)!=filename:continue
			var pos=list.get_item_rect(i).get_center()
			if not Rect2(Vector2.ZERO,list.size).has_point(pos):return false
			await window_click(picker,list.global_position+pos,add)
			return list.is_selected(i)
	return false

func click_frame(t):
	record_step("frame",{"t":t})
	var sheet=editor.timeline
	await click(sheet.global_position+Vector2(sheet.px(t),sheet.HEADER+10))
	expect(is_equal_approx(editor.frame,float(t)),"timeline frame "+str(t))

func choose_format(fmt):
	record_step("menu",{"format":fmt})
	await click(editor.chrome.buttons.format.box.get_center())
	var menu=editor.get_node_or_null("OutputFormats")
	if not menu or not menu.visible: return false
	for step in menu.item_count+1:
		var index=menu.get_focused_item()
		if index>=0 and menu.get_item_text(index).to_lower().begins_with(fmt+" "):
			await key(KEY_ENTER)
			return editor.output_format==fmt and (not is_instance_valid(menu) or not menu.visible)
		await key(KEY_DOWN)
	return false

func start_trace(name):
	DirAccess.make_dir_recursive_absolute(output)
	trace_file=FileAccess.open(output.path_join(name+".jsonl"),FileAccess.WRITE)
	if not trace_file:
		failures.append("trace")
		push_error("Cannot open UI trace in "+output)
		return
	record_step("scenario",{"script":get_script().resource_path,"args":Array(OS.get_cmdline_user_args())})

func record_step(action,params={},started=-1,result="ok"):
	if not trace_file:return
	step_id+=1
	var line={"step":step_id,"phase":phase,"action":action,"input":params,
		"window":[root.size.x,root.size.y],"result":result,
		"elapsed_ms":0 if started<0 else Time.get_ticks_msec()-started}
	trace_file.store_line(JSON.stringify(line))
	trace_file.flush()

func wait_until(condition:Callable,description:String,timeout_ms=3000):
	var start=Time.get_ticks_msec()
	while not condition.call():
		if Time.get_ticks_msec()-start>=timeout_ms:
			record_step("wait",{"for":description},start,"timeout")
			return false
		await process_frame
	record_step("wait",{"for":description},start)
	return true

func save_evidence(label,region=Rect2i()):
	if not visual:return
	var img=root.get_texture().get_image()
	if region.has_area():
		var crop=region.intersection(Rect2i(Vector2i.ZERO,img.get_size()))
		if not crop.has_area():
			failures.append("empty crop "+label)
			return
		img=img.get_region(crop)
	var err=img.save_png(output.path_join(label+".png"))
	if err!=OK:
		failures.append("capture "+label)
		push_error("Could not save "+label)
	record_step("capture",{"file":label+".png"},-1,error_string(err))

func hit_error(control):
	if not control.is_visible_in_tree():return "hidden"
	if control is BaseButton and control.disabled:return "disabled"
	var at=control.get_global_rect().get_center()
	if not root.get_visible_rect().has_point(at):return "outside viewport"
	move(at)
	var hit=root.gui_get_hovered_control()
	if hit!=control:
		return "blocked by "+(str(hit.get_path()) if hit else "no hit")
	return ""

func click_control(control,title):
	var start=Time.get_ticks_msec()
	var issue=hit_error(control)
	if issue.is_empty():
		await click(control.get_global_rect().get_center())
	record_step("control",{"name":title},start,"ok" if issue.is_empty() else issue)
	if not issue.is_empty():
		await screenshot("blocked-"+str(step_id))
	return issue

func layer_named(title):
	var ids=[]
	for i in editor.r.layers.size():
		if editor.r.layers[i].title==title: ids.append(i)
	if ids.size()!=1:
		expect(false,"expected one layer named "+title)
		return
	record_step("layer",{"name":title})
	await choose_layer(ids[0])
