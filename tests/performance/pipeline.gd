extends SceneTree
const Bake=preload("res://editor/export/bake.gd")

func _initialize():
	run.call_deferred()

func measure(label,fn):
	var times=[]
	var check=0.0
	for i in 204:
		var start=Time.get_ticks_usec()
		var value=fn.call(i)
		if i>=12: times.append(Time.get_ticks_usec()-start)
		check+=value
	times.sort()
	print(label," us median=",times[96]," p95=",times[182]," check=",check)

func run():
	var e=load("res://editor/main.tscn").instantiate()
	root.add_child(e)
	e.reset_doc(e.Demo.make())
	var r=e.r
	measure("seek",func(i):
		e.seek((i%96)*0.5)
		return e.stage.geo[1][50].x)
	measure("refresh",func(_i):
		e.refresh()
		return e.stage.geo[1][50].x)
	measure("bake",func(i):
		var frame=Bake.sample(r,i%48)
		return frame[1].xy.length())
	quit()
