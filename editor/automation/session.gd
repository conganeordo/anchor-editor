extends Node
## One opt-in private mailbox per editor. Never accept file paths or scripts.
const Ops=preload("operations.gd")
var folder=""
var writable=false
var busy=false
var delay=0.0
var e
var last_preview=""

func start(editor,args):
	var index=args.find("--ipc")
	if index<0 or index+1>=args.size(): return
	var path=args[index+1]
	if not path.is_absolute_path() or DirAccess.make_dir_absolute(path)!=OK:
		editor.refresh("IPC 需要新的会话目录")
		return
	var marker=FileAccess.open(path.path_join("active"),FileAccess.WRITE)
	if not marker: return
	marker.store_string(str(OS.get_process_id()))
	marker.close()
	folder=path
	e=editor
	writable="--ipc-write" in args
	editor.add_child(self)
	e.refresh("IPC · "+("可写" if writable else "只读"))

func _exit_tree():
	if folder!="": DirAccess.remove_absolute(folder.path_join("active"))

func _process(dt):
	delay-=dt
	if busy or delay>0: return
	delay=0.08
	for name in DirAccess.get_files_at(folder):
		if not name.begins_with("anchor-") or not name.ends_with(".request"): continue
		var path=folder.path_join(name)
		var req=JSON.parse_string(FileAccess.get_file_as_string(path))
		if DirAccess.remove_absolute(path)!=OK: continue
		busy=true
		var result=await dispatch(Ops.Doc.map_values(req,false))
		var tmp=path.get_basename()+".response"
		var f=FileAccess.open(tmp,FileAccess.WRITE)
		if f:
			f.store_string(JSON.stringify(result))
			f.close()
			DirAccess.rename_absolute(tmp,path.get_basename()+".result")
		busy=false
		break

func dispatch(q):
	if not q is Dictionary: return Ops.fail("invalid request")
	if e.dragging!="" or e.dialog_open or e.exporting: return Ops.fail("editor busy")
	var action=q.get("action","inspect")
	if action=="screenshot":
		if DisplayServer.get_name()=="headless": return Ops.fail("graphics required")
		await RenderingServer.frame_post_draw
		var img=e.get_viewport().get_texture().get_image().get_region(Rect2i(e.stage.get_global_rect()))
		return {"ok":true,"png":Marshalls.raw_to_base64(img.save_png_to_buffer()),"frame":e.frame}
	if action=="seek" or action=="play":
		var t=q.get("frame",0)
		var clip=q.get("clip",e.r.current)
		if not e.r.clips.has(clip) or not t is int or t<0 or t>e.r.clips[clip].length: return Ops.fail("invalid playhead")
		if not q.get("dry_run",false):
			e.playing=false
			e.r.current=clip
			e.animating=true
			e.seek(t)
			e.playing=action=="play"
		return {"ok":true,"frame":t,"clip":clip}
	var text=Ops.Doc.encode(e.r)
	var version=(text+str(e.r.get_instance_id())+":"+str(e.session.revision)).sha256_text()
	var r=Ops.Doc.decode(text)
	if not r: return Ops.fail("invalid document")
	if action=="inspect":
		if not q.has("frame"): q.frame=roundi(e.frame)
		var result=Ops.inspect(r,q,version)
		result.merge({"selected":e.stage.selected,"active":e.stage.active,"dirty":e.dirty,"playhead":e.frame,"writable":writable})
		return result
	if action=="validate": return Ops.validate(r)
	if not writable: return Ops.fail("read-only session")
	if q.get("version")!=version: return Ops.fail("stale version")
	if action=="undo":
		if e.history.is_empty(): return Ops.fail("nothing to undo")
		if not q.get("dry_run",false): e.back(e.history,e.future)
		return {"ok":true}
	if action!="apply": return Ops.fail("unknown action")
	var change=Ops.change(r,q,version)
	if not change.ok: return change
	change.erase("data")
	var signature=(version+JSON.stringify(q.ops)).sha256_text()
	if q.get("dry_run",false):
		last_preview=signature
		return change
	if signature!=last_preview: return Ops.fail("preview this exact edit first")
	last_preview=""
	e.remember()
	e.r=r
	e.timeline.detach()
	e.animating=true
	e.seek(r.cursor)
	return change
