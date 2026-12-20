extends RefCounted

const Form=preload("../ui/rig_form.gd")

static func rebase_offsets(r,a,f):
	for clip in a.get("tracks",{}):
		var keys=a.tracks[clip].get("relative",[])
		if keys.is_empty(): continue
		var at=r.cursor if clip==r.current else 0
		var shift=f.offset-r.Motion.sample(keys,at)
		for k in keys: k.value+=shift

static func configure(e,id,parent,direction,options,rebase):
	var r=e.r
	var a=r.points[id]
	if not r.can_parent(id,parent) or not r.can_parent(id,direction) or parent==direction:
		return "需要两个不同的上游点，不能循环引用"
	if options.min_angle>options.max_angle: return "角度下限不能高于上限"
	var origin=r.points[parent].p
	var axis=r.points[direction].p-origin
	if axis.length()<0.0001: return "两个参考点重合，请先拉开距离"
	var f=a.get("attachment",{}).duplicate()
	var switched=a.get("parent",-1)!=parent or f.get("direction",-1)!=direction
	if rebase or switched:
		f={"origin":origin,"axis":axis,"offset":a.p-origin,"direction":direction}
	f.merge(options,true)
	e.remember()
	if switched and a.has("attachment"):
		f.offset=f.offset.rotated(-deg_to_rad(clampf(f.angle,f.min_angle,f.max_angle)))
	if switched or rebase: rebase_offsets(r,a,f)
	a.parent=parent
	a.attachment=f
	a.follow=true
	r.ensure_rest()
	e.seek(e.frame)
	return ""

static func show(e):
	var id=e.stage.active
	if id<0 or e.r.points.size()<3:
		e.refresh("先选中一个锚点，另需两个参考点")
		return
	var a=e.r.points[id]
	var f=a.get("attachment",{})
	var d=Form.new()
	var ids=[]
	var labels=[]
	for i in e.r.points.size():
		if e.r.can_parent(id,i):
			ids.append(i)
			labels.append("%d  %s"%[i+1,e.r.points[i].get("title","锚点")])
	if ids.size()<2:
		d.free()
		e.refresh("可用的上游不足两个")
		return
	var p=maxi(0,ids.find(a.get("parent",-1)))
	var origin=d.choice("原点",labels,p)
	var axis=d.choice("方向",labels,ids.find(f.direction) if not f.is_empty() else (1 if p==0 else 0))
	var mode=d.choice("绑定",["保留基准","按当前姿势重绑","解除局部坐标"],0)
	var fields={}
	for row in [["translation","位置继承",1],["rotation","旋转继承",1],["scale","缩放继承",0]]:
		fields[row[0]]=d.number(row[1],f.get(row[0],row[2]))
	for row in [["angle","偏移 °",0],["min_angle","下限 °",-360],["max_angle","上限 °",360]]:
		fields[row[0]]=d.number(row[1],f.get(row[0],row[2]),-360,360,0.1)
	d.info.text="旋转继承设为 0 可保持世界朝向。绝对锁定、旧版固定或跟随关闭时暂停继承。"
	d.open(e,"锚点 · 局部坐标",func():
		if mode.selected==2:
			e.remember()
			a.erase("attachment")
			e.refresh("已解除局部坐标，保留上游")
			return ""
		var options={}
		for k in fields: options[k]=fields[k].value
		return configure(e,id,ids[origin.selected],ids[axis.selected],options,mode.selected==1))
