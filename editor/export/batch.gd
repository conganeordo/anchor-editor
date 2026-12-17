extends RefCounted
const Job=preload("render_job.gd")
const Sheet=preload("sheet.gd")
const Settings=preload("res://addons/anchor/rendering/render_settings.gd")
const Doc=preload("res://addons/anchor/core/document.gd")
signal progress(text,fraction)
var folder=""
var path=""
var problem=""
var completed=0
var cancelled=false
var current_job
var rig
var options

func _init(source,config):
	rig=source
	options=config.duplicate(true)

func cancel():
	cancelled=true
	if current_job: current_job.cancel()

static func settings(r,title):
	var cfg=Settings.DEFAULTS.duplicate()
	cfg.merge(r.clips[title].get("render",{}),true)
	return cfg

static func check(r,opt):
	var errors=[]
	var notes=[]
	if opt.titles.is_empty(): errors.append("至少选择一个片段")
	if not (opt.png or opt.motion or opt.sheet): errors.append("至少选择一种输出")
	if opt.sheet and (opt.limit<16 or opt.limit>8192 or opt.pad<0 or opt.pad>256): errors.append("图集上限 16–8192，边距 0–256")
	var used=[]
	for title in opt.titles:
		if not r.clips.has(title):
			errors.append("未知片段 "+title)
			continue
		var slug=title.validate_filename().strip_edges().to_lower()
		var base=slug.get_slice(".",0)
		if slug=="" or slug.ends_with(".") or base in ["con","prn","aux","nul"] or base.match("com?") or base.match("lpt?") or slug in used: errors.append("目录名无效或重名 "+title)
		used.append(slug)
		var clip=r.clips[title]
		var cfg=settings(r,title)
		var err=Settings.validate(cfg,clip.length)
		if err!="": errors.append(title+" · "+err)
		elif opt.sheet and maxi(cfg.width,cfg.height)+opt.pad*2>opt.limit: errors.append(title+" · 单帧加边距超过图集上限")
		if clip.keys.size()==1: notes.append(title+" · 单帧姿势")
		for obj in r.points+r.layers:
			for lane in obj.get("tracks",{}).get(title,{}).values():
				if lane.size()==1: notes.append(title+" · "+obj.get("title","锚点")+" · 单键轨道")
	if not r.layers.any(func(l): return l.visible): errors.append("没有可见图层")
	for l in r.layers:
		for fx in l.get("effects",[]):
			if fx.enabled and fx.id not in r.Effects.types(): notes.append(l.title+" · 缺少插件，跳过效果 "+fx.id)
		if l.ids.is_empty(): notes.append(l.title+" · 未绑定静态层")
		if l.ids.any(func(i): return i<0 or i>=r.points.size()): errors.append(l.title+" · 锚点引用无效")
		if l.assets.is_empty(): errors.append(l.title+" · 缺少贴图")
		if l.variant<0 or l.variant>=l.assets.size(): errors.append(l.title+" · 当前贴图引用无效")
		for key in l.get("skins",{}):
			if l.skins[key]<0 or l.skins[key]>=l.assets.size(): errors.append(l.title+" · 皮肤引用无效 "+key)
		for j in l.assets.size():
			var asset=l.assets[j]
			if not asset is Dictionary or not asset.get("tex") or not asset.get("png"): errors.append(l.title+" · 缺少贴图 "+str(j))
			elif j and l.assets[0] is Dictionary and l.assets[0].get("tex") and asset.tex.get_size()!=l.assets[0].tex.get_size(): notes.append(l.title+" · 备选贴图尺寸不同")
	if opt.markers:
		var names=[]
		for a in r.points:
			var title=a.get("title","")
			if title=="": continue
			if title in names: errors.append("挂点重名 "+title)
			names.append(title)
		if names.is_empty(): notes.append("未命名锚点不会导出")
	if errors.is_empty() and Doc.decode(Doc.encode(r))==null: errors.append("工程含无效约束、片段、轨道或资源引用")
	return {"errors":errors,"notes":notes}

func relay(msg,u,title,index):
	progress.emit(title+" · "+msg,(index+u)/options.titles.size())

func run(host,parent):
	var report=check(rig,options)
	if not report.errors.is_empty():
		problem=" · ".join(report.errors)
		return false
	var prefix="Anchor_"+Time.get_datetime_string_from_system().replace(":","")
	for i in 1000:
		var candidate=parent.path_join(prefix+("_"+str(i) if i else ""))
		if DirAccess.make_dir_absolute(candidate)==OK:
			folder=candidate
			break
	if folder=="":
		problem="无法新建输出目录"
		return false
	path=folder
	var index=0
	for title in options.titles:
		var cfg=settings(rig,title)
		var job=Job.new(rig,"png",cfg,title)
		current_job=job
		job.folder=folder.path_join(title.validate_filename().strip_edges())
		if DirAccess.make_dir_absolute(job.folder)!=OK:
			problem="无法创建目录 "+job.folder
			return false
		job.count=Settings.limit(cfg,job.rig.duration)-cfg.start
		job.camera=Settings.bounds(cfg)
		job.include_markers=options.markers
		job.save_sequence=options.png
		job.progress.connect(relay.bind(title,index))
		if options.motion and not await job.bake(host):
			problem=title+" · "+job.problem
			return false
		if options.sheet: job.sheet=Sheet.new(job,options)
		job.completed=0
		if (options.png or options.sheet) and not await job.sequence(host):
			problem=title+" · "+job.problem
			return false
		completed+=job.count
		index+=1
	return true
