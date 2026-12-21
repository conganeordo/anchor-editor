extends RefCounted
## Test actual texel coverage on both sides of every declared interface.
const Player=preload("res://addons/anchor/playback/anchor_player.gd")
const Doc=preload("res://addons/anchor/core/document.gd")
var images={}
var previous={}

func nearby(layer,geo,box):
	var tris=[]
	for k in range(0,layer.tris.size(),3):
		var a=geo[layer.tris[k]]
		var bounds=Rect2(a,Vector2.ZERO).expand(geo[layer.tris[k+1]]).expand(geo[layer.tris[k+2]])
		if box.intersects(bounds,true): tris.append(k)
	return tris

func solid(layer,geo,pos,candidates):
	if layer.has("cut"):
		var a=geo[layer.cut[0]]
		if (geo[layer.cut[1]]-a).cross(pos-a)<0: return false
	if layer.get("opacity",1.0)<0.5 or not layer.get("visible",true): return false
	var tex=layer.assets[layer.variant].tex
	if not images.has(tex): images[tex]=tex.get_image()
	var image=images[tex]
	for t in candidates:
		var a=layer.tris[t]
		var b=layer.tris[t+1]
		var c=layer.tris[t+2]
		var ab=geo[b]-geo[a]
		var ac=geo[c]-geo[a]
		var den=ab.cross(ac)
		if absf(den)<0.000001: continue
		var d=pos-geo[a]
		var x=d.cross(ac)/den
		if x< -0.0001 or x>1.0001: continue
		var y=ab.cross(d)/den
		if y< -0.0001 or x+y>1.0001: continue
		var uv=layer.coords[a]*(1-x-y)+layer.coords[b]*x+layer.coords[c]*y
		if not Rect2(Vector2.ZERO,Vector2(1.0001,1.0001)).has_point(uv): continue
		var px=Vector2i((uv*Vector2(image.get_size()-Vector2i.ONE)).round())
		if image.get_pixelv(px).a*layer.get("opacity",1.0)>=0.5: return true
	return false

# Sweep full texel columns through both layers in the moving interface frame.
# Width counts the longest continuous span, not the sum of disconnected islands.
func bridge(l,p,r,q,a,b,depth,box):
	var w=clampi(ceili(a.distance_to(b)),1,512)
	var h=clampi(ceili(absf(depth)),1,128)
	var normal=(b-a).normalized().orthogonal()
	var left=nearby(l,p,box)
	var right=nearby(r,q,box)
	var run=0
	var best=0
	for x in w:
		var pos=a.lerp(b,(x+0.5)/w)
		var both=true
		for y in h:
			var at=pos+normal*((y+0.5)/h-0.5)*absf(depth)
			if not solid(l,p,at,left) or not solid(r,q,at,right):
				both=false
				break
		run=run+1 if both else 0
		best=maxi(run,best)
	return float(best)/w

func inspect(r,geo,label,frame,values=null):
	var rows=[]
	for i in r.layers.size():
		var l=r.layers[i]
		for s in l.get("seams",[]):
			var mode=s.get("mode","weld")
			if mode not in ["region","weld","probe"] or s.get("disabled",false): continue
			var a=geo[i][s.edge[0]]
			var b=geo[i][s.edge[1]]
			var c=geo[s.other][s.paired[0]]
			var d=geo[s.other][s.paired[1]]
			var axis=(b-a).normalized()
			var mid=(a+b)*0.5
			var delta=mid-(c+d)*0.5
			if mode=="weld": mid-=delta*0.5
			else: mid-=(d-c).normalized().orthogonal()*s.overlap*0.5
			var title=l.title+" → "+r.layers[s.other].title
			var extent=absf(s.overlap) if mode=="probe" else minf(4,absf(s.overlap))
			var half=(b-a)*0.5
			var origin=(a+b)*0.5 if mode=="probe" else mid
			var bounds=Rect2(origin-half,half*2).abs().grow(extent*0.5+0.01)
			var ratio=bridge(l,geo[i],r.layers[s.other],geo[s.other],origin-half,origin+half,extent,bounds)
			var threshold=s.width if mode=="probe" else minf(0.65,s.width)
			if ratio<threshold:
				rows.append("%s · %s    %s    连续覆盖 %.1f%% < %.1f%%"%[label,frame,title,ratio*100,threshold*100])
			if values!=null: values.append({"index":i,"other":s.other,"edge":s.edge,"title":title,"ratio":ratio,"minimum":threshold,"hits":7,"jump":0.0})
			if mode=="probe": continue
			var n=0
			var depth=minf(absf(s.overlap)*0.3,2.0)
			var offset_max=axis*minf(a.distance_to(b),c.distance_to(d))*0.3
			var box=Rect2(mid-offset_max,2*offset_max).abs().grow(depth+0.01)
			var left=nearby(l,geo[i],box)
			var right=nearby(r.layers[s.other],geo[s.other],box)
			for k in range(-3,4):
				var p=mid+axis*(k*minf(a.distance_to(b),c.distance_to(d))/10)
				var ok=true
				for offset in ([0.0] if depth<0.1 else [-depth,0.0,depth]):
					var sample=p+axis.orthogonal()*offset
					if not solid(l,geo[i],sample,left) or not solid(r.layers[s.other],geo[s.other],sample,right):
						ok=false
						break
				if ok: n+=1
			var key=str([i,s.edge,s.other])
			var jump=delta.distance_to(previous.get(key,delta))
			previous[key]=delta
			if values!=null: values.append({"index":i,"other":s.other,"edge":s.edge,"title":l.title+" → "+r.layers[s.other].title,"hits":n,"jump":jump})
			if n<7 or jump>3:
				rows.append("%s · %s    %s → %s    实色 %d/7    间距变化 %.2f px"%[label,frame,l.title,r.layers[s.other].title,n,jump])
	return rows

static func open(host):
	host.playing=false
	host.dialog_open=true
	var dialog=AcceptDialog.new()
	dialog.title="连接体检 · 已标记接口 · 实色阈值 50% · 间距突变 > 3 px"
	host.add_child(dialog)
	var report=TextEdit.new()
	report.custom_minimum_size=Vector2(730,390)
	report.editable=false
	dialog.add_child(report)
	dialog.confirmed.connect(host.close_dialog.bind(dialog))
	dialog.canceled.connect(host.close_dialog.bind(dialog))
	dialog.popup_centered()
	var actor=Player.new()
	dialog.add_child(actor)
	actor.visible=false
	actor.set_process(false)
	actor.playing=false
	var r=Doc.decode(Doc.encode(host.r))
	if not r or not actor.install(r):
		report.text="工程无效"
		return
	var audit=load("res://editor/rigging/interface_check.gd").new()
	var rows=PackedStringArray()
	var names=r.clips.keys()
	var total=0
	for j in names.size():
		var name=names[j]
		actor.play_clip(name)
		audit.previous.clear()
		for t in r.duration:
			actor.seek(t)
			rows.append_array(audit.inspect(r,actor.view.geo,name,t))
			total+=1
			if total%8==0:
				report.text="检查中  %s  %d / %d"%[name,t,r.duration]
				await host.get_tree().process_frame
				if not is_instance_valid(dialog) or not dialog.visible: return
		var target=names[(j+1)%names.size()]
		actor.smooth_fade=true
		actor.play_contact_synced(target,0.15)
		for t in 9:
			actor.advance(1.0/60)
			rows.append_array(audit.inspect(r,actor.view.geo,name+" → "+target,t))
	report.text="采样 %d 帧及相邻片段 0.15 秒过渡，%d 条提示。仅检查焊接与区域接口，透明设计请人工复核。\n"%[total,rows.size()]+"\n".join(rows)
