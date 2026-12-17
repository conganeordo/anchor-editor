extends RefCounted

# Original layered illustration. Rasterize once so the example edits just like imported PNGs.
static func art(w,h,body):
	var img=Image.new()
	var svg='<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d"><g stroke="#15243a" stroke-width="4" stroke-linejoin="round" stroke-linecap="round" fill="#fff1d7">'%[w*2,h*2,w,h]+body+'</g></svg>'
	var err=img.load_svg_from_string(svg)
	assert(err==OK)
	return img

static func piece(r,title,w,h,body,x,y,ids,soft=false):
	var l=r.layer(title,art(w,h,body),Vector2(x,y),ids,soft)
	l.size=Vector2(w,h)
	return l

static func make():
	var r=preload("res://addons/anchor/rigging/rig.gd").new()
	r.point(Vector2(0,-63),true)
	r.point(Vector2(0,39),true)
	for side in [-1,1]:
		r.point(Vector2(32*side,37))
		r.point(Vector2(53*side,106))
		r.point(Vector2(45*side,177))
		r.point(Vector2(53*side,-43))
		r.point(Vector2(83*side,15))
		r.point(Vector2(100*side,72))
	piece(r,"围巾 · 飘带",163,96,'<path fill="#ff7046" d="M154 13Q98 2 78 26T6 40L20 60 4 80Q62 100 99 62L156 33Z"/><path stroke="#ffbf67" stroke-width="8" d="M39 48L32 83"/>',-143,-83,[0,r.point(Vector2(-71,-37)),r.point(Vector2(-119,-19))],true)
	for side in [-1,1]:
		var i=2 if side<0 else 8
		var s="左" if side<0 else "右"
		piece(r,s+"臂 · 柔性",100,160,'<g transform="'+('translate(100 0) scale(-1 1)' if side<0 else '')+'"><path d="M8 34Q4 11 24 7 40 3 49 21L91 127 55 141Z"/><path fill="#9ccbd0" stroke="none" d="M10 30L58 134 70 128 33 50Z"/><path fill="#ff794b" d="M52 119L87 104Q109 144 77 153Q55 159 52 119Z"/><path fill="#344661" d="M44 105L87 89 93 105 50 122Z"/><path d="M30 37L52 28"/></g>',-127 if side<0 else 27,-69,[i+3,i+4,i+5],true)
		piece(r,s+"腿 · 大腿",56,115,'<rect x="5" y="3" width="46" height="109" rx="22" fill="#394d69"/><path stroke="#607491" stroke-width="9" d="M18 30V73"/><circle cx="28" cy="93" r="13" fill="#24324d"/>',32*side-28,15,[i,i+1])
		# Orient a local vertical limb along its actual rest segment.
		var l=r.layers.back()
		l.local=[Vector2(28,22),Vector2(28,22)+Vector2(0,r.points[i].p.distance_to(r.points[i+1].p))]
		piece(r,s+"腿 · 小腿",56,112,'<rect x="6" y="4" width="44" height="104" rx="20"/><path fill="#99cace" stroke="none" d="M8 34H19V95H8Z"/><path fill="#ff784a" d="M6 47H50V61H6Z"/><path d="M7 78H49"/>',53*side-28,87,[i+1,i+2])
		r.layers.back().local=[Vector2(28,19),Vector2(28,19+r.points[i+1].p.distance_to(r.points[i+2].p))]
		var shoe='<g transform="'+('translate(81 0) scale(-1 1)' if side<0 else '')+'"><path fill="#ff784a" d="M7 8H49L53 17Q76 17 77 37L75 44H5Z"/><path d="M5 35H77V44H5Z"/><path stroke="#fff1d7" d="M47 17L41 24M57 20L52 27"/></g>'
		l=piece(r,s+"鞋",81,48,shoe,45*side-(54 if side<0 else 27),158,[i+2])
		l.assets.append(r.asset(art(81,48,shoe.replace("#ff784a","#35dfba"))))
	piece(r,"飞行夹克",154,157,'<path d="M23 32Q77 -10 131 32L146 116Q146 149 77 149T8 116Z"/><path fill="#9dcbd1" stroke="none" d="M14 101Q54 146 142 111Q141 147 77 147T11 114Z"/><path d="M77 42V135M17 91L48 103 40 121M137 91L106 103 114 121"/><rect x="87" y="59" width="35" height="22" rx="6" fill="#354c68"/><path stroke="#52ecd2" d="M96 70H111"/><path fill="#ff7447" d="M17 14Q77 0 137 14L134 43Q77 64 20 43Z"/>',-77,-89,[0,1,2,8,5,11])
	piece(r,"星际猫 · 头盔",220,184,'<path d="M23 91L25 9Q26 1 36 7L76 33Q111 24 144 33L184 7Q194 1 195 9L197 91Z"/><path fill="#ff9166" stroke="none" d="M38 27L66 44 39 63ZM182 27L154 44 181 63Z"/><rect x="13" y="35" width="194" height="140" rx="66"/><rect x="3" y="88" width="214" height="53" rx="16" fill="#ff794b"/><rect x="22" y="56" width="176" height="105" rx="52" fill="#192e48"/><path fill="none" stroke="#365573" stroke-width="9" d="M42 95Q50 72 80 72H112"/><path stroke="#60f3d1" stroke-width="11" d="M72 99V116M148 99V116"/><path fill="none" stroke="#60f3d1" d="M96 119Q103 130 110 119Q117 130 124 119"/><path stroke="#fa9275" stroke-width="6" d="M49 124H59M161 124H171"/><path fill="#ffd469" d="M158 34L164 46 178 48 168 58 170 72 158 65 146 72 148 58 138 48 152 46Z"/>',-110,-224,[0,r.point(Vector2(0,-150))])
	r.layers[0].wind=true
	var parents=[-1,0,1,2,3,0,5,6,1,8,9,0,11,12,0,14,0]
	var names=["身体","腰","左髋","左膝","左踝","左肩","左肘","左腕","右髋","右膝","右踝","右肩","右肘","右腕","围巾中段","围巾末端","头顶"]
	for i in parents.size():
		var a=r.points[i]
		a.title=names[i]
		a.fixed=false
		if parents[i]>=0: a.parent=parents[i]
		if i in [0,1,2,5,8,11]: a.block=true
	# Both sleeves pass in front of the jacket, behind the helmet.
	r.clips[r.current].order=[{"t":0,"value":[0,2,3,4,6,7,8,9,1,5,10],"curve":"step"}]
	r.keys[0]=r.pose()
	r.keys[48]=r.pose()
	r.solve(4,Vector2(-103,122))
	r.solve(13,Vector2(155,-83))
	r.keys[24]=r.pose()
	r.restore(r.keys[0])
	return r

