extends SceneTree
const Ops=preload("operations.gd")
const Delivery=preload("delivery.gd")
const Preview=preload("preview.gd")

func _initialize():
	run.call_deferred()

func run():
	var args=OS.get_cmdline_user_args()
	var parsed=JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var q=Ops.Doc.map_values(parsed,false)
	var result=await execute(q)
	var f=FileAccess.open(args[1],FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(result))
		f.close()
	quit()

func execute(q):
	var text=FileAccess.get_file_as_string(q.source)
	var r=Ops.Doc.decode(text)
	if not r: return Ops.fail("cannot read Anchor project")
	var version=text.sha256_text()
	match q.action:
		"inspect": return Ops.inspect(r,q,version)
		"validate": return Ops.validate(r)
		"apply":
			var result=Ops.change(r,q,version)
			if not result.ok: return result
			var data=result.data
			result.erase("data")
			if not q.dry_run:
				if not q.out or FileAccess.file_exists(q.out) or DirAccess.dir_exists_absolute(q.out): return Ops.fail("choose a new output file")
				if FileAccess.get_file_as_string(q.source).sha256_text()!=version: return Ops.fail("source changed")
				var f=FileAccess.open(q.out,FileAccess.WRITE)
				if not f: return Ops.fail("output unavailable")
				f.store_string(data)
				f.close()
				if FileAccess.get_sha256(q.out)!=result.result_version:
					DirAccess.remove_absolute(q.out)
					return Ops.fail("output failed verification")
				result.path=q.out
			return result
		"preview": return await Preview.render(root,r,q)
		"export": return await Delivery.export_clips(root,r,q)
	return Ops.fail("unknown action")
