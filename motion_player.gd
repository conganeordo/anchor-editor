extends Node2D
## Dependency-free player for AVM1 .motion.json files.
@export_file("*.json") var source=""
@export var playing=true
@export var speed=1.0
@export var skin=""
signal animation_event(event_name)

var data={}
var cursor=0.0

func _ready():
	texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	if source!="": load_file(source)

func load_file(path):
	var pack=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not pack is Dictionary or pack.get("anchor_motion")!=1: return false
	if not pack.get("layers") is Array or not pack.get("frames") is Array or pack.frames.is_empty(): return false
	if not pack.get("fps") is float or pack.fps<=0 or not pack.get("events") is Array: return false
	for l in pack.layers:
		if not l is Dictionary or not l.get("uv") is Array or not l.get("triangles") is Array or not l.get("images") is Array or not l.get("skins") is Dictionary: return false
		var uv=PackedVector2Array()
		for t in l.uv:
			if not t is Array or t.size()!=2 or not t[0] is float or not t[1] is float: return false
			uv.append(Vector2(t[0],t[1]))
		l.uv=uv
		if l.triangles.size()%3!=0: return false
		for i in l.triangles:
			if not i is float or i<0 or i>=uv.size() or floor(i)!=i: return false
		l.triangles=PackedInt32Array(l.triangles)
		for i in l.images.size():
			var img=Image.new()
			if not l.images[i] is String or img.load_png_from_buffer(Marshalls.base64_to_raw(l.images[i]))!=OK: return false
			l.images[i]=ImageTexture.create_from_image(img)
		for v in l.skins.values():
			if not v is float or v<0 or v>=l.images.size(): return false
	for frame in pack.frames:
		if not frame is Array or frame.size()!=pack.layers.size(): return false
		for i in frame.size():
			var s=frame[i]
			if not s is Dictionary or not s.get("xy") is String or not s.get("variant") is float or not s.get("opacity") is float: return false
			if s.variant<0 or s.variant>=pack.layers[i].images.size(): return false
			var bytes=Marshalls.base64_to_raw(s.xy)
			if bytes.size()!=8*pack.layers[i].uv.size(): return false
			var pts=PackedVector2Array()
			for j in range(0,bytes.size(),8):
				var v=Vector2(bytes.decode_float(j),bytes.decode_float(j+4))
				if not v.is_finite(): return false
				pts.append(v)
			s.xy=pts
	for ev in pack.events:
		if not ev is Dictionary or not ev.get("t") is float or not ev.get("name") is String: return false
	data=pack
	seek(0)
	return true

func seek(t):
	if data.is_empty(): return
	cursor=fposmod(t,data.frames.size())
	queue_redraw()

func _process(dt):
	if not playing or data.is_empty(): return
	var old=cursor
	seek(old+dt*data.fps*speed)
	for ev in data.events:
		var crossed=(old<ev.t and ev.t<=cursor) if old<=cursor else (old<ev.t or ev.t<=cursor)
		if speed>0 and crossed: animation_event.emit(ev.name)

func _draw():
	if data.is_empty(): return
	var a=data.frames[int(cursor)]
	var b=data.frames[(int(cursor)+1)%data.frames.size()]
	var t=cursor-floor(cursor)
	for i in data.layers.size():
		var l=data.layers[i]
		var verts=a[i].xy.duplicate()
		if t>0:
			for j in verts.size(): verts[j]=verts[j].lerp(b[i].xy[j],t)
		var texture=l.images[int(l.skins.get(skin,a[i].variant))]
		var colors=PackedColorArray([Color(1,1,1,lerpf(a[i].opacity,b[i].opacity,t))])
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(),l.triangles,verts,colors,l.uv,PackedInt32Array(),PackedFloat32Array(),texture.get_rid())
