extends SceneTree

const Regions=preload("res://editor/project/regions.gd")
var failed=false

func check(ok,label):
	if not ok:
		printerr("FAIL ",label)
		failed=true

func verify_pixels(img,m):
	var restored=Image.create_empty(img.get_width(),img.get_height(),false,Image.FORMAT_RGBA8)
	var area=0
	for p in m.parts:
		area+=p.area
		var crop=Regions.crop(img,p)
		restored.blend_rect(crop,Rect2i(Vector2i.ZERO,crop.get_size()),p.box.position)
	check(restored.get_data()==img.get_data(),"reassembled pixels")
	var mask=BitMap.new()
	mask.create_from_image_alpha(img,0.0)
	check(area==mask.get_true_bit_count(),"each pixel belongs to one part")

func _initialize():
	var m=Regions.new()
	var img=Image.create_empty(30,22,false,Image.FORMAT_RGBA8)
	m.scan(img)
	check(m.parts.is_empty() and m.error!="","empty image")
	# A U enclosing a separate square, a diagonal neighbour and a stray pixel.
	for box in [Rect2i(2,2,2,15),Rect2i(2,15,16,2),Rect2i(16,2,2,15),Rect2i(7,6,4,4)]:
		img.fill_rect(box,Color.WHITE)
	img.set_pixel(11,10,Color(1,1,1,0.5))
	img.set_pixel(26,20,Color(1,1,1,1.0/255))
	m.scan(img)
	check(m.parts.size()==3 and m.hit(Vector2i(11,10))==m.hit(Vector2i(8,8)),"diagonal connectivity")
	check(m.hit(Vector2i(5,5))==-1,"transparent gap")
	verify_pixels(img,m)
	check(m.collect_specks()==1 and m.parts.size()==2,"group speck")
	verify_pixels(img,m)
	check(not m.cut(0,true,0),"reject empty cut")
	check(m.cut(0,true,9),"split bridge")
	verify_pixels(img,m)
	m.merge([1,0])
	check(m.parts.size()==2,"merge in reverse order")
	verify_pixels(img,m)
	m.scan(img)
	check(m.parts.size()==3,"reset")
	if not failed:print("PASS transparent component scan, cuts and exact pixel recovery")
	quit(int(failed))
