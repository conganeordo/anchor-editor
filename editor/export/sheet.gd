extends RefCounted
const Bake=preload("bake.gd")
var folder
var cell
var grid
var pad
var count
var page
var info

func _init(job,options):
	folder=job.folder
	pad=options.pad
	count=job.count
	var cfg=job.config
	cell=Vector2i(cfg.width,cfg.height)+Vector2i.ONE*pad*2
	grid=Vector2i(options.limit/cell.x,options.limit/cell.y)
	grid.x=mini(grid.x,count)
	var scale=cfg.height/float(cfg.view_height)
	var origin=-job.camera.position*scale
	var r=job.rig
	info={"anchor_sheet":1,"name":r.current,"fps":r.fps,"loop":options.loop,"start":cfg.start,"scale":scale,
		"origin":[origin.x,origin.y],"pages":[],"frames":[],"events":[]}
	for ev in r.clips[r.current].events:
		if ev.t>=cfg.start and ev.t<=cfg.start+count: info.events.append({"t":ev.t-cfg.start,"name":ev.name})
	if options.markers: info.markers=[]

func push(img,r,i):
	var capacity=grid.x*grid.y
	var slot=i%capacity
	if slot==0:
		var rows=ceili(float(mini(capacity,count-i))/grid.x)
		page=Image.create(cell.x*grid.x,cell.y*rows,false,Image.FORMAT_RGBA8)
		page.fill(Color.TRANSPARENT)
		info.pages.append("sheet_%03d.png"%info.pages.size())
	var pos=Vector2i(slot%grid.x,slot/grid.x)*cell+Vector2i.ONE*pad
	if img.get_format()!=Image.FORMAT_RGBA8: img.convert(Image.FORMAT_RGBA8)
	page.blit_rect(img,Rect2i(Vector2i.ZERO,img.get_size()),pos)
	info.frames.append({"page":info.pages.size()-1,"rect":[pos.x,pos.y,img.get_width(),img.get_height()]})
	if info.has("markers"): info.markers.append(Bake.markers(r))
	if slot+1==capacity or i+1==count:
		if page.save_png(folder.path_join(info.pages.back()))!=OK: return false
		page=null
	if i+1==count:
		var file=FileAccess.open(folder.path_join("sheet.json"),FileAccess.WRITE)
		if not file: return false
		file.store_string(JSON.stringify(info))
		file.flush()
		return file.get_error()==OK
	return true
