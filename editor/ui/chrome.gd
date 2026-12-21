extends RefCounted
const Icons=preload("res://editor/ui/icons.gd")
const BASE=Color("101011")
const PANEL=Color("19191b")
const BAR=Color("1e1e20")
const BORDER=Color("303033")
const TEXT=Color("e4e4e8")
const DIM=Color("97979f")
const ICON=Color("bebec7")
const ACCENT=Color("afafff")
const ACTIVE=Color("36354c")
const TOP=42
const TOOLS=36
const FOOT=22
var editor:WeakRef
var e:
	get: return editor.get_ref()
var buttons={}
var mouse=Vector2(-1,-1)

func setup(owner):
	editor=weakref(owner)
	owner.mouse_exited.connect(func():
		mouse=Vector2(-1,-1)
		e.queue_redraw())

func add(id,x,y,icon,tip,callback,on=false,width=28,label="",enabled=true):
	var box=Rect2(x,y,width,26)
	var hovered=box.has_point(mouse)
	var primary=id=="export"
	var bg=ACCENT if primary else (ACTIVE if on else (Color("343438") if hovered and enabled else Color.TRANSPARENT))
	if id in ["format","commands"] and not hovered: bg=Color("262629")
	if hovered and on: bg=Color("464560")
	if primary and hovered: bg=Color("c7c7ff")
	if bg.a>0: e.rect(box,bg,4)
	var color=Color("55555b") if not enabled else (BASE if primary else (ACCENT if on else (TEXT if hovered else ICON)))
	var mid=box.get_center()
	if icon!="": Icons.paint(e,icon,mid if label=="" else Vector2(x+15,mid.y),color)
	if label!="":
		var left=27 if icon!="" else 0
		var gap=18 if id=="format" else 0
		e.draw_string(e.font,Vector2(x+left,y+17),label,HORIZONTAL_ALIGNMENT_CENTER,width-left-gap,12,color)
		if gap: Icons.paint(e,"chevron",Vector2(box.end.x-11,mid.y),DIM,12)
	buttons[id]={"box":box,"tip":tip,"call":callback,"icon":icon,"enabled":enabled}

func hit(at):
	for entry in buttons.values():
		if entry.box.has_point(at): return entry
	return {}

func separator(x,y):
	e.draw_rect(Rect2(x,y+5,1,16),BORDER)

func draw():
	buttons.clear()
	var w=int(e.size.x)
	var h=int(e.size.y)
	var end=h-e.timeline_height
	var x=w-e.RIGHT
	var l=e.LEFT
	var y=8
	e.rect(Rect2(0,0,w,h),BASE)
	e.rect(Rect2(0,0,w,TOP-1),PANEL)
	Icons.paint(e,"logo",Vector2(21,21),ACCENT,22)
	e.label_at(38,26,"ANCHOR",TEXT,14)
	separator(110,y)
	add("new",120,y,"new","新建空白工程   Ctrl+N",e.new_project)
	add("open",150,y,"open","打开工程   Ctrl+O",e.browse.bind("open"))
	add("save",180,y,"save","保存工程   Ctrl+S",e.save_project)
	add("more",210,y,"more","更多文件操作",e.file_menu)
	separator(247,y)
	add("undo",256,y,"undo","撤销   Ctrl+Z",e.back.bind(e.history,e.future),false,28,"",not e.history.is_empty())
	add("redo",286,y,"redo","重做   Ctrl+Y",e.back.bind(e.future,e.history),false,28,"",not e.future.is_empty())
	separator(323,y)
	add("import",332,y,"image","导入图片或 PSD",e.browse.bind("import"))
	add("audio",362,y,"audio","导入参考音频   Shift+Delete 移除",e.browse.bind("audio"),e.r.clips[e.r.current].has("guide"))
	var doc=e.session.path.get_file().trim_suffix(".anchor.json") if e.session.path!="" else "未命名工程"
	if e.dirty: doc+="  •"
	e.draw_string(e.font,Vector2(400,26),doc,HORIZONTAL_ALIGNMENT_CENTER,w-800,13,TEXT if e.dirty else DIM)
	add("commands",w-362,y,"search","查找命令   Ctrl+Shift+P",e.command_palette,false,88,"命令  ")
	add("help",w-268,y,"help","快速上手与最近工程   F1",e.show_help)
	add("left",w-232,y,"left_panel","显示或隐藏图层面板",e.toggle_side.bind(0),e.left_hidden)
	add("right",w-202,y,"right_panel","显示或隐藏属性面板",e.toggle_side.bind(1),e.right_hidden)
	separator(w-166,y)
	add("format",w-157,y,"","选择导出格式",e.format_menu,false,76,e.output_format.to_upper())
	add("settings",w-77,y,"settings","导出设置与取景",e.export_dialog)
	add("export",w-42,y,"export","导出动画   Ctrl+E",e.browse.bind("sequence"),false,32)
	if l>0:
		e.rect(Rect2(0,TOP,l,end-TOP),PANEL)
		Icons.paint(e,"layers",Vector2(18,60),DIM)
		e.label_at(33,65,"图层",TEXT,13)
		e.label_at(66,65,str(e.r.layers.size()),DIM,11)
		var picked=e.stage.selected>=0
		var depth=e.r.draw_order().find(e.stage.selected)
		add("stack",l-94,47,"layers","查看遮挡顺序 · 点击画布或 Alt+单击",e.relations.toggle.bind(e),e.relations.picking,26,"",not e.r.layers.is_empty())
		add("duplicate",l-65,47,"copy","复制图层   Ctrl+D",e.duplicate_layer,false,26,"",picked)
		add("add",l-35,47,"plus","导入新图层",e.browse.bind("import"),false,26)
		e.rect(Rect2(0,end-33,l,1),BORDER)
		add("up",6,end-29,"up","图层上移",e.move_layer.bind(1),false,26,"",picked and depth<e.r.layers.size()-1)
		add("down",35,end-29,"down","图层下移",e.move_layer.bind(-1),false,26,"",depth>0)
		add("group",64,end-29,"group","图层分组",e.edit_name.bind("group"),false,26,"",picked)
		add("batch_layers",93,end-29,"settings","批量编辑图层",preload("res://editor/ui/batch_layers.gd").open.bind(e),false,26,"",not e.r.layers.is_empty())
		var count=e.frame_checks.visible_rows().size()
		add("issues",122,end-29,"check" if not count else "","当前帧检查 · 翻折和接缝",e.frame_checks.show.bind(e),count>0,26,("9+" if count>9 else "!"+str(count)) if count else "")
		add("remove",l-34,end-29,"trash","删除图层",e.remove_layer,false,26,"",picked)
	if e.RIGHT>0:
		e.rect(Rect2(x,TOP,e.RIGHT,end-TOP),PANEL)
		Icons.paint(e,"settings",Vector2(x+19,60),DIM)
		e.label_at(x+34,65,"属性",TEXT,13)
		if e.stage.active>=0:
			var pos=e.r.points[e.stage.active].p
			e.draw_string(e.font,Vector2(x+74,64),"X  %.1f     Y  %.1f"%[pos.x,pos.y],HORIZONTAL_ALIGNMENT_RIGHT,e.RIGHT-87,11,DIM)
		e.rect(Rect2(x+1,TOP+TOOLS-1,e.RIGHT-1,1),BORDER)
	y=TOP+5
	e.rect(Rect2(l+1,TOP,x-l-2,TOOLS-1),BAR)
	var a=l+7
	for i in 3:
		add(["select","pin","fix"][i],a+29*i,y,["cursor","pin","fix"][i],["选择和拖动   V","添加或共享锚点   A","切换绝对锁定   F"][i],e.set_tool.bind(i),e.tool==i and not e.stage.handles.visible)
	add("rotate",a+87,y,"rotate","旋转与缩放   R · 零个或一个锚点",e.toggle_handles,e.stage.handles.visible,28,"",e.stage.handles.available(e.stage))
	separator(a+121,y)
	add("mesh",a+128,y,"mesh","网格   M",e.toggle_mesh,e.stage.mesh)
	add("pins",a+157,y,"pins","显示或隐藏锚点",e.toggle_pins,e.stage.pins)
	add("snap",a+186,y,"snap","吸附到 8 像素网格",e.toggle_snap,e.snap)
	add("background",a+215,y,"bg","切换画布背景",e.cycle_bg)
	separator(a+249,y)
	var wide=x-l>=475
	add("mode",a+256,y,"animate" if e.animating else "edit","动画模式 · 点击切换至摆放" if e.animating else "摆放模式 · 点击切换至动画",e.toggle_mode,false,78 if wide else 28,("动画  " if e.animating else "摆放  ") if wide else "")
	if x-l>535:
		add("zoom_out",x-145,y,"minus","缩小画布",e.canvas_zoom.bind(1.0/1.2))
		add("zoom_in",x-68,y,"plus","放大画布",e.canvas_zoom.bind(1.2))
	e.draw_string(e.font,Vector2(x-117 if x-l>535 else x-86,64),"%d%%"%roundi(e.stage.zoom*100),HORIZONTAL_ALIGNMENT_CENTER,50,12,DIM)
	add("fit",x-36,y,"fit","适配画布",e.layout)
	e.rect(Rect2(0,h-FOOT,w,FOOT),BAR)
	var hovered=hit(mouse)
	var room=w-292
	if e.recovery_time!="":
		room-=105
		e.label_at(room+16,h-6,"恢复副本 "+e.recovery_time,DIM,11,101)
	if e.tool==1 and e.stage.selected>=0:
		e.label_at(12,h-6,"点图添加 · 点已有点共享 · V 返回",ACCENT,12,197)
		e.label_at(220,h-6,e.message,TEXT,12,room-208)
	else:
		e.label_at(12,h-6,hovered.tip if not hovered.is_empty() else e.message,TEXT,12,room)
	e.draw_string(e.font,Vector2(w-275,h-6),"%d 层    %d 锚点        Tab  专注模式       F1  帮助"%[e.r.layers.size(),e.r.points.size()],HORIZONTAL_ALIGNMENT_RIGHT,262,11,DIM)
