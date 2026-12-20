extends RefCounted

const Rig=preload("res://addons/anchor/rigging/rig.gd")

# Preview samples must leave the editable pose and layer variants unchanged.
static func draw(r,stage,frame,ghost_count,ghost_step,show_path):
	var preview=Rig.new()
	preview.points=r.points.duplicate(true)
	preview.layers=r.layers.duplicate(true)
	preview.clips=r.clips
	preview.current=r.current
	preview.mode=r.mode
	for offset in range(-ghost_count,ghost_count+1):
		var t=frame+offset*ghost_step
		if offset==0 or t<0 or t>r.duration: continue
		preview.sample(t)
		var meshes=preview.geometry_all()
		for i in preview.draw_order():
			var l=preview.layers[i]
			if l.visible: stage.ghosts.append([preview.triangles(l),meshes[i],preview.uvs(l),l.assets[l.variant].tex,offset,l.get("cut",[])])
	if show_path and stage.active>=0 and stage.active<r.points.size():
		var steps=mini(64,r.duration)
		for i in steps+1:
			preview.sample(float(i)*r.duration/steps)
			stage.trajectory.append(preview.points[stage.active].p)
	stage.queue_redraw()
