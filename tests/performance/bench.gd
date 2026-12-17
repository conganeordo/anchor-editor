extends SceneTree

func _initialize():
	var rig=preload("res://examples/demo.gd").make()
	var timings=[]
	var checksum=0.0
	for j in 150:
		var begin=Time.get_ticks_usec()
		rig.sample(j%rig.duration)
		for l in rig.layers:
			var v=rig.geometry(l)
			checksum+=v[0].x+v[-1].y
		if j>=6: timings.append(Time.get_ticks_usec()-begin)
	timings.sort()
	print("CPU pose + mesh us median=",timings[72]," p95=",timings[136]," checksum=",checksum)
	quit()
