extends RefCounted
## Unsaved state belongs to a particular revision, not to a button press.
## History never crosses a document boundary.
const Document=preload("res://addons/anchor/core/document.gd")
const RECOVERY_DIR="user://autosaves"
const SLOTS=12

var path=""
var saved_hash=""
var revision=0
var saved_revision=0
var serial=0
var pending=false
var error=""
var history=[]
var future=[]

func reset(file="",unsaved=false):
	path=file
	saved_hash=FileAccess.get_sha256(file) if file!="" else ""
	history.clear()
	future.clear()
	revision=0
	saved_revision=-1 if unsaved else 0
	serial=0
	pending=unsaved

func dirty():
	return revision!=saved_revision

func capture(rig,frame,selected,active,animating,channel):
	return {
		"points":rig.points.duplicate(true),
		"layers":rig.layers.duplicate(true),
		"clips":rig.clips.duplicate(true),
		"current":rig.current, "mode":rig.mode, "frame":frame,
		"selected":selected, "active":active, "animating":animating, "channel":channel
	}

func restore_rig(rig,state):
	rig.points=state.points
	rig.layers=state.layers
	rig.clips=state.clips
	rig.current=state.current
	rig.mode=state.mode

func remember(snapshot):
	history.append([revision,snapshot])
	if history.size()>60: history.pop_front()
	future.clear()
	serial+=1
	revision=serial
	pending=true

func previous():
	if history.is_empty(): return null
	return history.back()[1]

func transfer(src,dst,current):
	if src.is_empty(): return null
	dst.append([revision,current])
	var entry=src.pop_back()
	revision=entry[0]
	pending=dirty()
	return entry[1]

func has_conflict(file):
	if path.is_empty() or not FileAccess.file_exists(file): return false
	var same=ProjectSettings.globalize_path(file).simplify_path().nocasecmp_to(ProjectSettings.globalize_path(path).simplify_path())==0
	return same and not saved_hash.is_empty() and FileAccess.get_sha256(file)!=saved_hash

func save(r,file,allow_replace=false):
	error=""
	if not allow_replace and has_conflict(file):
		error="磁盘上的工程已被改动，请另存为新文件"
		return false
	var payload=Document.encode(r)
	if not write_verified(file,payload): return false
	path=file
	saved_hash=FileAccess.get_sha256(file)
	saved_revision=revision
	pending=false
	return true

func write_verified(file,payload):
	# Use a unique sibling file so an existing .tmp file never gets truncated.
	# Compare before replacing. Keep the candidate for recovery on rename errors.
	var candidate=file+".anchor-"+str(OS.get_process_id())+"-"+str(Time.get_ticks_usec())+".tmp"
	if DirAccess.dir_exists_absolute(file) or FileAccess.file_exists(candidate):
		error="路径不可写，请选择其他文件"
		return false
	var f=FileAccess.open(candidate,FileAccess.WRITE)
	if not f:
		error="无法写入文件 · "+error_string(FileAccess.get_open_error())
		return false
	f.store_string(payload)
	f.flush()
	var err=f.get_error()
	f.close()
	if err!=OK or FileAccess.get_file_as_string(candidate)!=payload:
		error="写入校验失败，未替换原文件"
		return false
	var previous=FileAccess.file_exists(file)
	var fallback=candidate+".previous"
	if previous and DirAccess.copy_absolute(file,fallback)!=OK:
		error="无法暂存原文件，新内容位于 "+candidate
		return false
	err=DirAccess.rename_absolute(candidate,file)
	if err!=OK:
		if previous and not FileAccess.file_exists(file):
			DirAccess.copy_absolute(fallback,file)
		error="保存失败，新内容仍在 "+candidate
		return false
	if previous: DirAccess.remove_absolute(fallback)
	return true

static func slot_path(i):
	return RECOVERY_DIR.path_join("slot-%02d.recovery"%i)

static func recovery_entries():
	var entries=[]
	for i in SLOTS+1:
		var file=slot_path(i) if i<SLOTS else "user://recovery.json"
		if not FileAccess.file_exists(file): continue
		var f=FileAccess.open(file,FileAccess.READ)
		if f==null: continue
		var parser=JSON.new()
		var header=parser.data if i<SLOTS and parser.parse(f.get_line())==OK else null
		var entry={"file":file,"source":"未命名工程","time":float(FileAccess.get_modified_time(file))}
		if header is Dictionary:
			entry.source=header.get("source",entry.source)
			if header.get("time") is float: entry.time=header.time
		entries.append(entry)
	entries.sort_custom(func(a,b): return a.time>b.time)
	return entries

static func read_recovery(file):
	var f=FileAccess.open(file,FileAccess.READ)
	if not f: return null
	if file!="user://recovery.json": f.get_line()
	return Document.decode(f.get_buffer(f.get_length()-f.get_position()).get_string_from_utf8())

func autosave(r):
	if not dirty(): return false
	if DirAccess.make_dir_recursive_absolute(RECOVERY_DIR)!=OK:
		error="无法创建自动恢复目录"
		return false
	var entries=recovery_entries().filter(func(a): return a.file!="user://recovery.json")
	var file=""
	if entries.size()==SLOTS:
		file=entries.back().file
	else:
		for i in SLOTS:
			if not FileAccess.file_exists(slot_path(i)):
				file=slot_path(i)
				break
	var stamp={"time":Time.get_unix_time_from_system(),"source":path.get_file() if not path.is_empty() else "未命名工程"}
	var payload=JSON.stringify(stamp)+"\n"+Document.encode(r)
	if not write_verified(file,payload): return false
	pending=false
	return true
