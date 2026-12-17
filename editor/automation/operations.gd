extends RefCounted
const Doc=preload("res://addons/anchor/core/document.gd")
const Clips=preload("res://editor/animation/clips.gd")
const Motion=preload("res://addons/anchor/core/motion.gd")
const Batch=preload("res://editor/export/batch.gd")

static func fail(message):
	return {"ok":false,"error":message}

static func inspect(r,q,version):
	var title=q.get("clip",r.current)
	if not r.clips.has(title): return fail("unknown clip")
	r.current=title
	var t=q.get("frame",0)
	if not t is int or t<0 or t>r.duration: return fail("invalid frame")
	r.sample(t)
	var result={"ok":true,"version":version,"clip":title,"frame":t,"clips":[],"pins":[],"layers":[],
		"units":"project px, +x right, +y down; zero-based frames; order back to front","order":r.draw_order()}
	for c in r.clips.values():
		result.clips.append({"name":c.title,"fps":c.fps,"length":c.length,"poses":c.keys.keys()})
	for i in r.points.size():
		var a=r.points[i]
		var flags=r.control(i)
		result.pins.append({"id":i,"name":a.get("title",""),"parent":a.get("parent",-1),"locked":r.locked(i),
			"block":flags.get("block",false),"follow":flags.get("follow",true),"position":[a.p.x,a.p.y],"tracks":tracks(a,title)})
	for i in r.layers.size():
		var l=r.layers[i]
		result.layers.append({"id":i,"name":l.title,"pins":l.ids,"tracks":tracks(l,title)})
	if q.has("fields"):
		if not q.fields is Array: return fail("fields must be an array")
		for k in ["pins","clips","layers","order"]:
			if k not in q.fields: result.erase(k)
	return result

static func tracks(obj,title):
	var out={}
	var lanes=obj.get("tracks",{}).get(title,{})
	for prop in lanes: out[prop]=lanes[prop].map(func(k):return k.t)
	return out

static func validate(r):
	var report=Batch.check(r,{"titles":r.clips.keys(),"png":true,"motion":false,"sheet":false,"markers":true})
	report.ok=report.errors.is_empty()
	report.loop_differences=[]
	if not report.ok: return report
	for title in r.clips:
		r.current=title
		for d in Clips.differences(r):
			report.loop_differences.append({"clip":title,"frames":[0,r.duration],"kind":d[0],"id":d[1],"message":d[2]})
	return report

static func change(r,q,version):
	if q.get("version")!=version: return fail("stale or missing version")
	if not q.get("ops") is Array or q.ops.is_empty(): return fail("expected operations")
	var changes=[]
	for i in q.ops.size():
		var op=q.ops[i]
		var error=edit(r,op) if op is Dictionary else "invalid operation"
		if error!="": return {"ok":false,"error":error,"index":i}
		changes.append(op)
	r.sample(clampf(r.cursor,0,r.duration))
	var data=Doc.encode(r)
	if Doc.decode(data)==null: return fail("invalid result")
	return {"ok":true,"changes":changes,"result_version":data.sha256_text(),"data":data}

static func edit(r,op):
	var title=op.get("clip",r.current)
	if not r.clips.has(title): return "unknown clip"
	r.current=title
	var t=op.get("frame",0)
	if not t is int or t<0 or t>r.duration: return "invalid frame"
	match op.get("op"):
		"derive":
			var name=op.get("name")
			if not name is String or name.strip_edges()=="" or r.clips.has(name): return "invalid clip name"
			var length=op.get("length",r.duration)
			var fps=op.get("fps",r.fps)
			if not length is int or length<1 or length>1000000 or not fps is int or fps<1 or fps>240: return "invalid timing"
			r.sample(t)
			if not Clips.derive(r,name): return "derive failed"
			r.clips[name].length=length
			r.clips[name].fps=fps
			r.cursor=0
		"pin":
			var id=op.get("id")
			if not id is int or id<0 or id>=r.points.size(): return "invalid anchor"
			var locked=r.points[id].get("locked",false)
			for key in Motion.track(r.points[id],title,"control"):
				if key.t>t: break
				locked=key.value.locked
			if locked: return "locked anchor"
			var p=op.get("position")
			if not p is Array or p.size()!=2: return "expected [x,y]"
			for n in p:
				if typeof(n) not in [TYPE_FLOAT,TYPE_INT] or not is_finite(n) or absf(n)>1e7: return "invalid position"
			var curve=op.get("curve","linear")
			if not Motion.valid_curve(curve): return "invalid curve"
			r.ensure_rest()
			Motion.put(Motion.track(r.points[id],title,"p",true),t,Vector2(p[0],p[1]),curve)
		"order":
			var order=op.get("value")
			if not order is Array or order.size()!=r.layers.size(): return "expected layer permutation"
			for i in r.layers.size():
				if not order[i] is int or not order.has(i): return "invalid layer order"
			var clip=r.clips[title]
			if not clip.has("order"): clip.order=[]
			Motion.put(clip.order,t,order,"step")
		_: return "unknown operation"
	return ""
