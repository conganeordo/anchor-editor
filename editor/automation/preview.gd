extends RefCounted
const Ops=preload("operations.gd")
const Stage=preload("res://addons/anchor/rendering/stage.gd")

static func render(host,r,q):
	var title=q.get("clip",r.current)
	if not r.clips.has(title): return Ops.fail("unknown clip")
	r.current=title
	var frames=q.get("frames",[0])
	var size=q.get("size",384)
	var pins=q.get("pins",[])
	if not frames is Array or frames.is_empty() or frames.size()>32 or not size is int or size<32 or size>1024: return Ops.fail("invalid preview dimensions")
	if not pins is Array: return Ops.fail("expected pin IDs")
	for id in pins:
		if not id is int or id<0 or id>=r.points.size(): return Ops.fail("invalid pin")
	for t in frames:
		if not t is int or t<0 or t>r.duration: return Ops.fail("invalid frame")
	var cfg=Ops.Batch.settings(r,title)
	var cols=mini(4,frames.size())
	var result={"ok":true,"frames":frames,"fps":r.fps,"clip":title,"columns":cols,"cell":size,"center":[cfg.x,cfg.y],"view_height":cfg.view_height}
	if q.dry_run: return result
	var vp=SubViewport.new()
	vp.size=Vector2i(size,size)
	vp.transparent_bg=true
	vp.disable_3d=true
	vp.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	host.add_child(vp)
	var canvas=Stage.new()
	vp.add_child(canvas)
	canvas.size=Vector2(vp.size)
	canvas.zoom=size/float(cfg.view_height)
	canvas.pan=-Vector2(cfg.x,cfg.y)*canvas.zoom
	canvas.clean=true
	canvas.rig=r
	var output=Image.create(cols*size,ceili(float(frames.size())/cols)*size,false,Image.FORMAT_RGBA8)
	var paths={}
	for i in frames.size():
		r.sample(frames[i])
		canvas.refresh()
		await RenderingServer.frame_post_draw
		var img=vp.get_texture().get_image()
		if not img or img.is_empty():
			vp.queue_free()
			return Ops.fail("preview requires graphics")
		img.convert(Image.FORMAT_RGBA8)
		for id in pins:
			var pos=Vector2i(r.points[id].p*canvas.zoom+canvas.pan+canvas.size*0.5)
			if not paths.has(id): paths[id]=[]
			paths[id].append(pos)
			for j in paths[id].size():
				var radius=3 if j==i else 1
				img.fill_rect(Rect2i(pos if j==i else paths[id][j],Vector2i.ONE).grow(radius),Color.CYAN)
		output.blit_rect(img,Rect2i(Vector2i.ZERO,vp.size),Vector2i(i%cols,i/cols)*size)
	vp.queue_free()
	if q.action=="preview" and q.has("out"):
		if not q.out or FileAccess.file_exists(q.out) or output.save_png(q.out)!=OK: return Ops.fail("choose a new PNG path")
		result.path=q.out
	else: result.png=Marshalls.raw_to_base64(output.save_png_to_buffer())
	return result
