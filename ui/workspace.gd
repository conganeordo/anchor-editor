extends RefCounted
## Keep panel dimensions local. Project files contain only authored data.
const FILE="user://workspace.cfg"

static func load_layout(e,path=FILE):
	var cfg=ConfigFile.new()
	if cfg.load(path)!=OK: return
	for field in ["left_pref","right_pref","timeline_pref"]:
		var value=cfg.get_value("panels",field,null)
		if value is int: e.set(field,clampi(value,150,1800))
	for section in ["变换","贴图","锚点"]:
		var value=cfg.get_value("collapsed",section,false)
		if value is bool: e.panels.folded_sections[section]=value

static func save_layout(e,path=FILE):
	var cfg=ConfigFile.new()
	for field in ["left_pref","right_pref","timeline_pref"]: cfg.set_value("panels",field,e.get(field))
	for title in e.panels.folded_sections: cfg.set_value("collapsed",title,e.panels.folded_sections[title])
	return cfg.save(path)

static func reset(e):
	e.left_pref=220
	e.right_pref=252
	e.timeline_pref=232
	e.left_hidden=false
	e.right_hidden=false
	e.before_focus=[false,false]
	e.panels.folded_sections.clear()
	e.panels.show_tab(0)
	e.layout()
	e.refresh("已恢复默认工作区")
