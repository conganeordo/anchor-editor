extends RefCounted
## Shared monochrome vectors. Rasterize once per size, tint at draw time.
const PATHS={
	"check":"M3 12l6 6L21 5",
	"logo":"M12 2 21 18 12 15 3 18Z M12 15v7 M8 12h8",
	"new":"M14 2H5v20h14V7z M14 2v6h5 M8 14h8 M12 10v8",
	"open":"M3 19V5h7l2 3h8v3 M3 19l3-8h16l-3 8z",
	"save":"M4 3h13l4 4v14H4z M8 3v6h8V3 M8 21v-7h9v7",
	"save_as":"M6 21H3V3h14l4 4v3 M7 3v6h8V3 M10 21l1-4 8-8 3 3-8 8z",
	"sample":"M3 6l9-4 9 4v12l-9 4-9-4z M3 6l9 4 9-4 M12 10v12 M8 4l9 4",
	"undo":"M9 5 3 11l6 6 M4 11h10q7 0 7 8",
	"redo":"M15 5l6 6-6 6 M20 11H10q-7 0-7 8",
	"image":"M3 4h13 M3 4v16h17V10 M3 17l5-5 4 4 3-3 5 5 M19 2v6 M16 5h6 M8 8h.1",
	"audio":"M9 18V5l11-2v13 M9 9l11-2 M9 18a3 3 0 1 1-6 0 3 3 0 1 1 6 0 M20 16a3 3 0 1 1-6 0 3 3 0 1 1 6 0",
	"search":"M17 10a7 7 0 1 1-14 0 7 7 0 1 1 14 0 M15 15l6 6",
	"help":"M22 12a10 10 0 1 1-20 0 10 10 0 1 1 20 0 M9 9a3 3 0 1 1 5 2l-2 2v1 M12 17h.1",
	"settings":"M3 6h5m4 0h9 M8 4h4v4H8z M3 12h11m4 0h3 M14 10h4v4h-4z M3 18h3m4 0h11 M6 16h4v4H6z",
	"export":"M12 16V3 M6 9l6-6 6 6 M3 14v6h18v-6",
	"layers":"M2 7l10-5 10 5-10 5z M2 12l10 5 10-5 M2 17l10 5 10-5",
	"left_panel":"M3 4h18v16H3z M9 4v16",
	"right_panel":"M3 4h18v16H3z M15 4v16",
	"bottom_panel":"M3 4h18v16H3z M3 14h18",
	"cursor":"M5 3l15 10-7 1-4 7z",
	"pin":"M4 5h8 M8 1v8 M20 12a6 6 0 1 1-12 0 6 6 0 1 1 12 0 M14 18v4 M14 12h.1",
	"fix":"M6 3h12l-2 9 4 4H4l4-4z M12 16v6",
	"rotate":"M3 11a9 9 0 1 1 3 8 M3 5v6h6 M12 9l3 3-3 3-3-3z",
	"mesh":"M4 3h16l1 17H3z M4 3l17 17 M20 3 3 20 M12 3v17 M4 12h16",
	"pins":"M9 7a3 3 0 1 1-6 0 3 3 0 1 1 6 0 M21 7a3 3 0 1 1-6 0 3 3 0 1 1 6 0 M15 18a3 3 0 1 1-6 0 3 3 0 1 1 6 0 M9 7h6 M7 10l4 5 M17 10l-4 5",
	"snap":"M3 4v10a9 9 0 0 0 18 0V4h-6v10a3 3 0 0 1-6 0V4z M3 9h6 M15 9h6",
	"bg":"M3 3h18v18H3z M3 12h18 M12 3v18 M4 10l6-6 M14 20l6-6",
	"fit":"M3 9V3h6 M15 3h6v6 M3 15v6h6 M15 21h6v-6 M8 12h8 M12 8v8",
	"edit":"M3 21l1-5L17 3l4 4L8 20z M14 6l4 4",
	"animate":"M3 5h18v14H3z M7 5v14 M17 5v14 M3 10h4 M17 10h4 M3 15h4 M17 15h4",
	"plus":"M5 12h14 M12 5v14",
	"minus":"M5 12h14",
	"up":"M12 20V4 M5 11l7-7 7 7",
	"down":"M12 4v16 M5 13l7 7 7-7",
	"chevron":"M6 9l6 6 6-6",
	"right":"M9 6l6 6-6 6",
	"copy":"M8 8h13v13H8z M4 16H3V3h13v1",
	"trash":"M3 6h18 M6 6l1 15h10l1-15 M9 6V3h6v3 M10 10v7 M14 10v7",
	"eye":"M2 12q10-15 20 0-10 15-20 0z M15 12a3 3 0 1 1-6 0 3 3 0 1 1 6 0",
	"hidden":"M3 3l18 18 M9 6q8-2 13 6l-3 4 M5 8l-3 4q5 8 13 6",
	"lock":"M5 10h14v11H5z M8 10V7a4 4 0 0 1 8 0v3 M12 14v3",
	"unlock":"M5 10h14v11H5z M8 10V7a4 4 0 0 1 8-1 M12 14v3",
	"play":"M6 3l14 9-14 9z",
	"pause":"M7 4v16 M17 4v16",
	"start":"M5 4v16 M19 5 9 12l10 7z",
	"prev":"M14 4l-8 8 8 8 5-8z M4 4v16",
	"next":"M10 4l8 8-8 8-5-8z M20 4v16",
	"key":"M12 2l10 10-10 10L2 12z M8 12h8 M12 8v8",
	"unkey":"M12 2l10 10-10 10L2 12z M8 12h8",
	"record":"M21 12a9 9 0 1 1-18 0 9 9 0 1 1 18 0 M16 12a4 4 0 1 1-8 0 4 4 0 1 1 8 0",
	"onion":"M16 12a7 7 0 1 1-14 0 7 7 0 1 1 14 0 M22 12a7 7 0 1 1-14 0 7 7 0 1 1 14 0",
	"clock":"M21 12a9 9 0 1 1-18 0 9 9 0 1 1 18 0 M12 7v5l4 2",
	"curve":"M4 19C14 19 10 5 20 5 M2 17h4v4H2z M18 3h4v4h-4z",
	"flag":"M5 21V4q4-3 8 0t8 0v10q-4 3-8 0t-8 0",
	"group":"M3 6h7l2 2h9v12H3z M12 11v6 M9 14h6",
	"wind":"M2 8h11a3 3 0 1 0-3-3 M2 12h17a3 3 0 1 0-3-3 M4 16h10a3 3 0 1 1-3 3",
	"rigid":"M4 4h16v16H4z M8 8h8v8H8z",
	"soft":"M3 5q5-3 9 0t9 0v14q-5 3-9 0t-9 0z M3 12q5-3 9 0t9 0",
	"texture":"M3 4h18v16H3z M3 17l6-6 4 4 3-3 5 5 M15 8h.1",
	"transform":"M3 8V3h5 M16 3h5v5 M21 16v5h-5 M8 21H3v-5 M7 7h10v10H7z",
	"fx":"M4 20l10-10 M12 12l3 3 M2 18l4 4 14-14-4-4z M6 3v6 M3 6h6 M19 15v6 M16 18h6",
	"link":"M10 7l3-3a5 5 0 0 1 7 7l-4 4a5 5 0 0 1-7 0 M14 17l-3 3a5 5 0 0 1-7-7l4-4a5 5 0 0 1 7 0",
	"unlink":"M15 4a5 5 0 0 1 6 6l-4 4 M9 20a5 5 0 0 1-6-6l4-4 M3 3l18 18",
	"split":"M12 21v-7 M12 14l8-9 M12 14 4 5 M4 11V5h6 M14 5h6v6",
	"brush":"M9 15 19 3l3 3-12 11 M10 17q0 5-8 4c4-2 0-6 6-6z",
	"mirror":"M12 2v20 M8 5 2 18h6z M16 5l6 13h-6z",
	"shield":"M12 2 4 5v7q1 6 8 10 7-4 8-10V5z M8 12l3 3 5-6",
	"power":"M12 2v10 M7 5a9 9 0 1 0 10 0",
	"recover":"M3 10a9 9 0 1 1 2 8 M3 4v6h6 M12 7v5l4 2",
	"more":"M5 12h.2 M12 12h.2 M19 12h.2"
}
static var cache={}
static func get_icon(id,px=16):
	var key=id+str(px)
	if cache.has(key): return cache[key]
	var img=Image.new()
	var svg='<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="96" height="96"><path d="'+PATHS[id]+'" fill="'+("white" if id=="play" else "none")+'" stroke="white" stroke-width="'+("3.6" if id in ["pause","more"] else "2.15")+'" stroke-linecap="round" stroke-linejoin="round"/></svg>'
	img.load_svg_from_string(svg)
	img.resize(px,px,Image.INTERPOLATE_LANCZOS)
	cache[key]=ImageTexture.create_from_image(img)
	return cache[key]

static func paint(canvas,id,center,color,px=16):
	canvas.draw_texture(get_icon(id,px),(center-Vector2.ONE*px*0.5).round(),color)
