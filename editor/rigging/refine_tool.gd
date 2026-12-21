extends RefCounted

const Refine=preload("res://editor/rigging/mesh_refine.gd")
var rect=Rect2()
var selected={}

func begin(host,pos):
	var i=host.stage.selected
	if i<0:return
	var layer=host.r.layers[i]
	if layer.get("locked",false) or not layer.has("coords"):return
	for j in host.r.layers.size():
		for seam in host.r.layers[j].get("seams",[]):
			if seam.get("mode")=="shared" and i in [j,seam.other]:
				host.refresh("请先解除共享网格，再单独加密")
				return
	host.dragging="refine"
	rect=Rect2(pos,Vector2.ZERO)
	preview(host,pos)

func preview(host,pos):
	rect.end=pos
	var stage=host.stage
	var layer=host.r.layers[stage.selected]
	selected=Refine.pick(layer.tris,stage.geo[stage.selected],rect,rect.size.length()*stage.zoom<4)
	host.message="将细分 %d 个三角形 · 松开应用 · Esc 取消"%selected.size()
	stage.queue_redraw()
	host.queue_redraw()

func draw(host):
	if host.dragging!="refine":return
	var stage=host.stage
	var tris=host.r.layers[stage.selected].tris
	var verts=stage.geo[stage.selected]
	stage.draw_set_transform(stage.center(),0,Vector2.ONE*stage.zoom)
	for t in selected:
		stage.draw_colored_polygon([verts[tris[t]],verts[tris[t+1]],verts[tris[t+2]]],Color("ffbe6350"))
	if rect.has_area():stage.draw_rect(rect.abs(),Color("ffbf6a"),false,1.5/stage.zoom)

func cancel(host):
	host.dragging=""
	selected.clear()
	host.message="已取消局部加密"
	host.stage.queue_redraw()
	host.queue_redraw()

func finish(host,pos):
	preview(host,pos)
	var layer=host.r.layers[host.stage.selected]
	var result=Refine.split(layer,selected)
	cancel(host)
	if result.has("error"):
		host.refresh(result.error)
		return
	host.remember()
	var count=result.coords.size()-layer.coords.size()
	for field in ["coords","weights","tris","material"]:
		if layer.has(field):layer[field]=result[field]
	host.refresh("已增加 %d 个顶点 · 共 %d 个 · Ctrl+Z 撤销"%[count,layer.coords.size()])
