extends RefCounted
const Ops=preload("operations.gd")
const Batch=Ops.Batch

static func files(job,opt):
	var names=[]
	if opt.motion: names.append("clip.motion.json")
	if opt.png:
		for i in job.count: names.append("%04d.png"%i)
	if opt.sheet:
		var cfg=job.config
		var capacity=(opt.limit/(cfg.width+2*opt.pad))*(opt.limit/(cfg.height+2*opt.pad))
		for i in ceili(job.count/float(capacity)): names.append("sheet_%03d.png"%i)
		names.append("sheet.json")
	return names

static func reuse(folder,old,entry):
	if old=="" or not FileAccess.file_exists(old.path_join("manifest.json")): return false
	var manifest=JSON.parse_string(FileAccess.get_file_as_string(old.path_join("manifest.json")))
	if not manifest is Dictionary or not manifest.get("clips") is Dictionary: return false
	var prior=manifest.clips.get(entry.title)
	if not prior is Dictionary or prior.get("key")!=entry.key or not prior.get("hashes") is Dictionary: return false
	var src=old.path_join(entry.dir)
	for name in entry.files:
		var digest=FileAccess.get_sha256(src.path_join(name))
		if not digest or digest!=prior.hashes.get(name): return false
	for name in entry.files:
		if DirAccess.copy_absolute(src.path_join(name),folder.path_join(name))!=OK: return false
	return true

static func export_clips(host,r,q):
	var opt={"motion":true,"png":false,"sheet":false,"pad":1,"limit":4096,"loop":true,"markers":true}
	for k in opt:
		if q.has(k):
			if typeof(q[k])!=typeof(opt[k]): return Ops.fail("invalid option "+k)
			opt[k]=q[k]
	var titles=q.get("titles",r.clips.keys())
	if not titles is Array or titles.any(func(t):return not t is String): return Ops.fail("invalid titles")
	var previous=q.get("previous","")
	if not previous is String or (previous!="" and not previous.is_absolute_path()): return Ops.fail("expected absolute previous folder")
	var check=Batch.check(r,{"titles":titles}.merged(opt))
	if not check.errors.is_empty(): return {"ok":false,"errors":check.errors}
	var manifest={"ok":true,"clips":{},"notes":check.notes,"reused":[],"path":q.out}
	if not q.out or DirAccess.dir_exists_absolute(q.out) or FileAccess.file_exists(q.out): return Ops.fail("choose a new output directory")
	var jobs={}
	for title in titles:
		var cfg=Batch.settings(r,title)
		var job=Batch.Job.new(r,"png",cfg,title)
		job.count=Batch.Settings.limit(cfg,job.rig.duration)-cfg.start
		job.camera=Batch.Settings.bounds(cfg)
		job.include_markers=opt.markers
		job.save_sequence=opt.png
		var slug=title.validate_filename().strip_edges()
		job.folder=q.out.path_join(slug)
		for obj in job.rig.points+job.rig.layers:
			for other in obj.get("tracks",{}).keys():
				if other!=title: obj.tracks.erase(other)
		var key=("export-v1"+JSON.stringify(opt)+Ops.Doc.encode(job.rig)).sha256_text()
		manifest.clips[title]={"title":title,"dir":slug,"files":files(job,opt),"hashes":{},"key":key}
		jobs[title]=job
	if q.dry_run: return manifest
	if DirAccess.make_dir_absolute(q.out)!=OK: return Ops.fail("cannot create output folder")
	for title in titles:
		var job=jobs[title]
		var entry=manifest.clips[title]
		if DirAccess.make_dir_absolute(job.folder)!=OK: return Ops.fail("cannot create clip folder")
		if reuse(job.folder,previous,entry):
			manifest.reused.append(title)
		else:
			if opt.motion and not await job.bake(host): return Ops.fail(job.problem)
			if opt.sheet: job.sheet=Batch.Sheet.new(job,opt)
			job.completed=0
			if (opt.png or opt.sheet) and not await job.sequence(host): return Ops.fail(job.problem)
		for name in entry.files:
			var digest=FileAccess.get_sha256(job.folder.path_join(name))
			if not digest: return Ops.fail("missing output "+name)
			entry.hashes[name]=digest
	var f=FileAccess.open(q.out.path_join("manifest.json"),FileAccess.WRITE)
	if not f: return Ops.fail("cannot write manifest")
	f.store_string(JSON.stringify(manifest))
	f.close()
	return manifest
