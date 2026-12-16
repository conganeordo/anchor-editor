extends RefCounted
## Original independent bitmap fixture. Every PNG shares the same 400 x 400
## design area so the registration survives ordinary image import.
const LAYERS=[
	["01 · Cable",'<path d="M160 321 Q 106 252 57 298 C 14 340 63 372 131 368 L 348 368" stroke-width="10" fill="none"/><path d="M160 321 Q 106 252 57 298 C 14 340 63 372 131 368 L 348 368" stroke="#8495ac" stroke-width="3" fill="none"/><rect x="317" y="354" width="39" height="25" rx="6" fill="#ffb354"/><path d="M358 361h16 M358 372h16 M329 360v13 M338 360v13"/>'],
	["02 · Lower",'<g transform="translate(160 321) rotate(-29.7)"><rect x="-21" y="-174" width="12" height="178" rx="6" fill="#6ca299"/><rect x="9" y="-169" width="12" height="178" rx="6" fill="#77dac0"/><rect x="-24" y="-119" width="48" height="9" rx="4" fill="#ffbe55"/><path d="M-9 -108l18 5-18 6 18 6-18 6 18 6-18 6 18 6-18 6 18 6-18 6 18 6-18 6 18 6-18 6 18 6" fill="none" stroke="#ecf3d0" stroke-width="3"/></g>'],
	["03 · Upper",'<g transform="translate(75 172) rotate(-28.1)"><rect x="-6" y="-17" width="191" height="34" rx="12" fill="#54d6b1"/><path d="M16 11H165" stroke="#38aa96" stroke-width="8"/><path d="M19 -10H121" stroke="#b2f1cf" stroke-width="3"/><path d="M88 -5L83 4M99 -5L94 4M110 -5L105 4" stroke-width="3"/></g><circle cx="75" cy="172" r="26" fill="#ffb858"/><circle cx="75" cy="172" r="13" fill="#f9e3b1"/><path d="M69 178l12 -12"/>'],
	["04 · Base",'<rect x="136" y="297" width="48" height="51" rx="23" fill="#fbb159"/><circle cx="160" cy="321" r="14" fill="#f9e3b1"/><rect x="199" y="319" width="32" height="22" rx="6" fill="#f57a45"/><path d="M68 353 Q70 327 115 327 L205 327 Q250 327 252 353Z" fill="#55d3ae"/><path d="M85 341H149" stroke="#b3f3d3" stroke-width="4"/><rect x="64" y="349" width="192" height="13" rx="6" fill="#406777"/>'],
	["05 · Shade",'<g transform="translate(238 85) rotate(-35)"><rect x="-30" y="-39" width="60" height="65" rx="20" fill="#faac49"/><path d="M-14 -29V-16 M0 -29V-16 M14 -29V-16" stroke-width="5"/><path d="M-72 83Q-67 4 0 4Q67 4 72 83Z" fill="#54d6b1"/><path d="M-62 80Q-52 25 -4 12Q-34 43 -29 80Z" fill="#42b299" stroke="none"/><path d="M26 24Q45 35 50 51" fill="none" stroke="#a0f0c6" stroke-width="7"/><circle cx="0" cy="83" r="33" fill="#ffe7a7"/><path d="M-15 93Q0 106 15 93" fill="none" stroke="#fff9e7" stroke-width="6"/><rect x="-78" y="69" width="156" height="18" rx="9" fill="#ffbd59"/><circle cx="0" cy="0" r="15" fill="#ecdfbb"/><path d="M-5 0H5"/></g>']
]

static func save_image(path,body):
	var svg='<svg xmlns="http://www.w3.org/2000/svg" width="800" height="800" viewBox="0 0 400 400"><g stroke="#102037" stroke-width="5" stroke-linecap="round" stroke-linejoin="round">'+body+'</g></svg>'
	var img=Image.new()
	if img.load_svg_from_string(svg)!=OK: return false
	return img.save_png(path)==OK

static func create(dir):
	if DirAccess.make_dir_recursive_absolute(dir)!=OK: return []
	var paths=[]
	for item in LAYERS:
		var path=dir.path_join(item[0]+".png")
		if not save_image(path,item[1]): return []
		paths.append(path)
	var warm=LAYERS[-1][1].replace("#54d6b1","#ff8462").replace("#42b299","#dc5542").replace("#a0f0c6","#ffd499")
	if not save_image(dir.path_join("日落 · Sunset.png"),warm): return []
	return paths
