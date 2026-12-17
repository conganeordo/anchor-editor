extends RefCounted
## Variant IDs are local to a layer. Keep every index-bearing field aligned
## when its library changes, including inactive clips and unkeyed rest poses.

static func label(layer,i):
	return layer.asset_names[i] if layer.has("asset_names") else "贴图 %02d"%(i+1)

static func ensure_labels(layer):
	if layer.has("asset_names"): return
	var labels=[]
	for i in layer.assets.size(): labels.append(label(layer,i))
	layer.asset_names=labels

static func references(r,index,slot):
	var l=r.layers[index]
	var poses=0
	var keys=0
	var skins=0
	for s in r.poses():
		if s.v[index]==slot: poses+=1
	for track in l.get("tracks",{}).values():
		for k in track.get("variant",[]):
			if k.value==slot: keys+=1
	for value in l.get("skins",{}).values():
		if value==slot: skins+=1
	return "引用此贴图的姿势 %d  ·  换图关键帧 %d  ·  套装 %d"%[poses,keys,skins]

static func reindex_assets(r,index,order,removed=-1,fallback=-1):
	var l=r.layers[index]
	var slots={}
	var assets=[]
	var labels=[]
	for old in order:
		slots[old]=assets.size()
		assets.append(l.assets[old])
		labels.append(label(l,old))
	if removed>=0: slots[removed]=slots[fallback]
	l.assets=assets
	l.asset_names=labels
	l.variant=slots[l.variant]
	for s in r.poses(): s.v[index]=slots[s.v[index]]
	for track in l.get("tracks",{}).values():
		for k in track.get("variant",[]): k.value=slots[k.value]
	for name in l.get("skins",{}): l.skins[name]=slots[l.skins[name]]

static func move(r,index,slot,destination):
	var order=range(r.layers[index].assets.size())
	if slot not in order or destination not in order or slot==destination: return false
	order.insert(destination,order.pop_at(slot))
	reindex_assets(r,index,order)
	return true

static func remove(r,index,slot,fallback):
	var order=range(r.layers[index].assets.size())
	if slot not in order or fallback not in order or slot==fallback: return false
	order.erase(slot)
	reindex_assets(r,index,order,slot,fallback)
	return true
