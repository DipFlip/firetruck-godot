class_name FireHUD
extends Control

const INK := Color("294754")
const PAPER := Color("eff8fc")
const MUTED := Color("688a9b")
const TEAL := Color("51b5cc")
const ORANGE := Color("ec806c")
const TEXT_SPEED := 1.5
const WATER_DROP:=preload("res://assets/ui/water_drop.svg")
var game: Node3D
# Mission labels remain hidden data sinks for mission/debug tooling.
var mission_label: Label
var detail_label: Label
var heading_label: Label
var water_label: Label
var speed_label: Label
var location_label: Label
var prompt_label: Label # Plain message; prompt_rich shows it with control glyphs.
var prompt_rich: RichTextLabel
var dialogue_panel: SpeechFrame
var speaker_label: Label
var dialogue_label: RichTextLabel
var footer: RichTextLabel
var toast_label: Label
var pause_panel: Panel
var pause_help: RichTextLabel
var pause_title: Label
var menu_button: Button
var main_menu: Control
var menu_titles: Array[Label]=[]
var menu_start: Button
var menu_hint: Label
var resume_button: Button
var sound_label: Label
var sound_button: Button
var pause_resume_selected:=true
const GAME_TITLE:="FIRE AWAY!"
var portrait: TextureRect
var continue_label: Label
var font: Font
var bold: FontVariation
var time := 0.0
var text_clock := 0.0
var char_count := 0
var full_text := ""
var speaker_key := "DISPATCH"
var voice: AudioStreamPlayer
var syllables: Array[AudioStreamWAV] = []
var voice_random := RandomNumberGenerator.new()
var talk_tween: Tween
var map_open := false
var toast_panel: Panel
var prompt_panel: Panel
var hud_group: Control
var portrait_atlas := preload("res://assets/portraits/neighbours.png")
var winter_portrait_atlas := preload("res://assets/portraits/winter_neighbours.png")
var shown_water := 1.0
var drawn_picture: Array=[]
var drawn_overlay: Array=[]
var gauge: Control
var water_activity:=0.0
var water_empty_time:=0.0
var water_gauge_scale:=1.0
var water_gauge_offset:=Vector2.ZERO
const WATER_ENTRANCE_SECONDS:=.68
const WATER_ENTRANCE_LEAD:=.9
var water_entrance_clock:=0.0
var water_entrance_scale:=0.0
var radio_idle := 0.0
var auto_close_delay := -1.0
var touch_mode:=false:
	set(value):
		if value==touch_mode: return
		touch_mode=value
		# Touch screens show named on-screen buttons until a pad is used.
		if game and game.controls: game.controls.set_touch_device(value)
var touch_portrait:=false
var last_window_size:=Vector2i.ZERO
var dialogue_layout_width:=-1.0
var bubble_slot:=-1
const SCENE_MARGIN:=4.0 # Space kept around the truck and speaker.
const TAIL_INSET:=52.0 # The tail stays this far from a balloon corner.
const TAIL_GAP:=26.0
const PAN_COST:=2.5 # A pixel of camera movement against one of tail length.
var bubble_detach_blend:=0.0
var settled_clock:=0.0
var settled_plan: Dictionary={}
const BUBBLE_MOVE_TIME:=.7
var bubble_position_ready:=false
var bubble_move_from:=Vector2.ZERO
var bubble_follow_target:=Vector2.ZERO
var bubble_move_elapsed:=BUBBLE_MOVE_TIME
var bubble_leaving:=false
var bubble_exit_offset:=Vector2.ZERO
var dialogue_text:="" # Plain words; the label shows dialogue_source with glyphs.
var dialogue_source:=""
var dialogue_pages: Array[String]=[]
var page_index:=0
var dialogue_font_size:=19
var open_grace:=0.0

func style(color: Color, radius: int = 20, shadow: bool = true) -> StyleBoxFlat:
	var s:=StyleBoxFlat.new()
	s.bg_color=color
	s.set_corner_radius_all(radius)
	s.set_border_width_all(3)
	s.border_color=INK
	if shadow:
		s.shadow_color=Color(.10,.20,.27,.25)
		s.shadow_size=2
		s.shadow_offset=Vector2(0,5)
	return s

func panel(parent: Node, rect: Rect2, color: Color, radius: int = 20) -> Panel:
	var p:=Panel.new()
	parent.add_child(p)
	p.position=rect.position
	p.size=rect.size
	p.add_theme_stylebox_override("panel",style(color,radius))
	p.mouse_filter=Control.MOUSE_FILTER_IGNORE
	return p

func words(parent: Node, rect: Rect2, value: String, size_px: int, color: Color = INK, heavy: bool = false) -> Label:
	var l := Label.new()
	parent.add_child(l)
	l.position=rect.position
	l.size=rect.size
	l.text=value
	l.add_theme_font_override("font",bold if heavy else font)
	l.add_theme_font_size_override("font_size",size_px)
	l.add_theme_color_override("font_color",color)
	l.mouse_filter=Control.MOUSE_FILTER_IGNORE
	return l

func rich(parent: Node, rect: Rect2, size_px: int, color: Color = INK, heavy: bool = false) -> RichTextLabel:
	var l:=RichTextLabel.new()
	parent.add_child(l)
	l.position=rect.position
	l.size=rect.size
	l.bbcode_enabled=true
	l.scroll_active=false
	l.add_theme_font_override("normal_font",bold if heavy else font)
	l.add_theme_font_override("bold_font",bold)
	l.add_theme_font_size_override("normal_font_size",size_px)
	l.add_theme_font_size_override("bold_font_size",size_px)
	l.add_theme_color_override("default_color",color)
	l.mouse_filter=Control.MOUSE_FILTER_IGNORE
	return l

# Control glyphs sized to sit in a line of text like an emoji.
func glyph_size(size_px: int) -> int:
	return int(round(size_px*1.3))

func _ready() -> void:
	texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	var regular:=FontVariation.new()
	regular.base_font=preload("res://assets/fonts/Nunito.ttf")
	regular.variation_opentype={"weight":600.0}
	font=regular
	bold=FontVariation.new()
	bold.base_font=regular.base_font
	bold.variation_opentype={"weight":850.0}
	# The gauge is its own layer beneath the moving arrow, map and reticle, so
	# those can animate without the gauge being rebuilt every frame.
	gauge=Control.new()
	gauge.name="WaterGauge"
	gauge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	gauge.mouse_filter=Control.MOUSE_FILTER_IGNORE
	gauge.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	gauge.show_behind_parent=true
	gauge.draw.connect(func():
		if game and game.truck: _draw_water(gauge))
	add_child(gauge)
	hud_group=Control.new()
	add_child(hud_group)
	hud_group.hide()
	mission_label=words(hud_group,Rect2(),"",20)
	detail_label=words(hud_group,Rect2(),"",15)
	heading_label=words(hud_group,Rect2(),"",12)
	water_label=words(hud_group,Rect2(),"",12)
	speed_label=words(hud_group,Rect2(),"",12)
	location_label=words(hud_group,Rect2(),"",12)
	prompt_panel=panel(self,Rect2(450,807,540,42),PAPER,18)
	prompt_label=words(prompt_panel,Rect2(16,6,508,28),"",15,INK,true)
	prompt_label.hide()
	prompt_rich=rich(prompt_panel,Rect2(16,6,508,30),15,INK,true)
	prompt_rich.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	prompt_rich.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	toast_panel=panel(self,Rect2(440,109,560,46),PAPER,18)
	toast_label=words(toast_panel,Rect2(15,7,530,30),"",16,INK,true)
	toast_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	footer=rich(self,Rect2(240,860,1180,30),12,INK,true)
	footer.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	footer.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	footer.add_theme_color_override("font_outline_color",PAPER)
	footer.add_theme_constant_override("outline_size",4)
	dialogue_panel=SpeechFrame.new()
	add_child(dialogue_panel)
	dialogue_panel.size=Vector2(540,200)
	dialogue_panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
	# SpeechFrame draws one continuous rounded outline, including its tail.
	dialogue_panel.add_theme_stylebox_override("panel",StyleBoxEmpty.new())
	speaker_label=words(dialogue_panel,Rect2(149,6,342,29),"",18,INK,true)
	speaker_label.text_overrun_behavior=TextServer.OVERRUN_NO_TRIMMING
	speaker_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	speaker_label.add_theme_constant_override("line_spacing",0)
	speaker_label.clip_text=true
	portrait=TextureRect.new()
	dialogue_panel.add_child(portrait)
	portrait.position=Vector2(30,48)
	portrait.size=Vector2(88,88)
	portrait.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	portrait.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var sh:=Shader.new()
	sh.code="""shader_type canvas_item;
uniform vec2 region_start=vec2(0.0);
uniform vec2 region_size=vec2(0.5);
uniform vec2 bob=vec2(0.0);
uniform float tilt=0.0;
void fragment(){
 vec2 local=(UV-region_start)/region_size;
 float edge=length(local-vec2(0.5))-0.495;
 float mask=1.0-smoothstep(-fwidth(edge),fwidth(edge),edge);
 vec2 p=(local-vec2(0.5))*0.90-bob;
 p=mat2(vec2(cos(tilt),-sin(tilt)),vec2(sin(tilt),cos(tilt)))*p+vec2(0.5);
 vec4 c=texture(TEXTURE,region_start+clamp(p,vec2(0.005),vec2(0.995))*region_size);
 COLOR=vec4(c.rgb,c.a*mask);
}"""
	var mat:=ShaderMaterial.new()
	mat.shader=sh
	portrait.material=mat
	dialogue_label=rich(dialogue_panel,Rect2(148,46,363,116),19,INK)
	dialogue_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	dialogue_label.visible_characters_behavior=TextServer.VC_CHARS_AFTER_SHAPING
	dialogue_label.add_theme_constant_override("line_separation",0)
	continue_label=words(dialogue_panel,Rect2(148,171,363,23),"",12,MUTED,true)
	continue_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	continue_label.hide()
	dialogue_panel.hide()
	pause_panel=panel(self,Rect2(446,163,548,568),PAPER,26)
	pause_title=words(pause_panel,Rect2(37,24,470,46),"Paused",30,INK,true)
	pause_help=rich(pause_panel,Rect2(38,91,475,435),18,INK)
	refresh_controls()
	resume_button=_pause_button("Resume",func(): game.set_paused(false))
	menu_button=_pause_button("Main menu",func(): game.return_to_main_menu())
	sound_label=words(pause_panel,Rect2(),"Sound",18,INK,true)
	sound_button=_pause_button("Sound: On",func(): game.toggle_sound())
	sound_button.add_theme_font_size_override("font_size",18)
	refresh_sound_button()
	select_pause_choice(true)
	pause_panel.hide()
	main_menu=Control.new()
	add_child(main_menu)
	main_menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var backdrop:=ColorRect.new()
	main_menu.add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color=INK
	# Slanted gold signage lettering over stacked coral and navy offsets.
	var signage:=FontVariation.new()
	signage.base_font=preload("res://assets/fonts/Bungee.ttf")
	signage.variation_transform=Transform2D(Vector2(1,.14),Vector2(0,1),Vector2.ZERO)
	for layer in [Color("17272f"),Color("cd7058"),Color("ffcf4a")]:
		var title:=Label.new()
		title.text=GAME_TITLE
		title.add_theme_font_override("font",signage)
		title.add_theme_color_override("font_color",layer)
		title.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		title.mouse_filter=Control.MOUSE_FILTER_IGNORE
		main_menu.add_child(title)
		menu_titles.append(title)
	menu_start=Button.new()
	main_menu.add_child(menu_start)
	menu_start.text="Start"
	menu_start.focus_mode=Control.FOCUS_NONE
	menu_start.add_theme_font_override("font",bold)
	menu_start.add_theme_font_size_override("font_size",22)
	menu_start.add_theme_color_override("font_color",INK)
	menu_start.add_theme_color_override("font_hover_color",INK)
	menu_start.add_theme_color_override("font_pressed_color",INK)
	menu_start.add_theme_stylebox_override("normal",style(ORANGE,18,false))
	menu_start.add_theme_stylebox_override("hover",style(Color("f5c79c"),18,false))
	menu_start.add_theme_stylebox_override("pressed",style(Color("d9705d"),18,false))
	menu_start.pressed.connect(func(): game.start_from_main_menu())
	menu_hint=words(main_menu,Rect2(),"",15,Color("c9e2e6"),true)
	menu_hint.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	main_menu.hide()
	voice=AudioStreamPlayer.new()
	voice.volume_db=-24
	voice.playback_type=AudioServer.PLAYBACK_TYPE_STREAM
	add_child(voice)
	_make_syllables()

func begin_dialogue(speaker: String, text: String) -> void:
	var next_speaker:=speaker.get_slice("  /",0)
	if next_speaker!=speaker_key or not dialogue_panel.visible: bubble_detach_blend=0.0
	speaker_key=next_speaker
	dialogue_panel.phone_mode=speaker_key=="DISPATCH"
	portrait.show()
	auto_close_delay=6.0 if dialogue_panel.phone_mode else -1.0
	var names: Dictionary={"DISPATCH":"Captain Robin","MAYA":"Maya","LEO":"Leo","JUNE":"June","OLIVER":"Oliver","ELSA":"Elsa","BRAM":"Bram","ASTRID":"Astrid","TORSTEN":"Torsten"}
	speaker_label.text=names.get(speaker_key,speaker_key.capitalize())
	var winter_cells: Dictionary={"ELSA":Vector2i(0,0),"BRAM":Vector2i(1,0),"ASTRID":Vector2i(0,1),"TORSTEN":Vector2i(1,1)}
	var is_winter_speaker:=winter_cells.has(speaker_key)
	var cells: Dictionary={"DISPATCH":Vector2i(0,0),"MAYA":Vector2i(1,0),"LEO":Vector2i(0,1),"JUNE":Vector2i(1,1),"ROWAN":Vector2i(0,1),"KIT":Vector2i(1,0),"SAMI":Vector2i(0,1),"NORA":Vector2i(1,1),"QUINN":Vector2i(0,1)}
	var cell: Vector2i=winter_cells[speaker_key] if is_winter_speaker else cells.get(speaker_key,Vector2i.ZERO)
	var source_atlas: Texture2D=winter_portrait_atlas if is_winter_speaker else portrait_atlas
	var atlas:=AtlasTexture.new()
	atlas.atlas=source_atlas
	var half:=source_atlas.get_size()/2
	atlas.region=Rect2(Vector2(cell)*half,half)
	var single:=speaker_key in ["OLIVER","ROWAN"]
	portrait.texture=preload("res://assets/portraits/rowan.png") if speaker_key=="ROWAN" else preload("res://assets/portraits/oliver.png") if speaker_key=="OLIVER" else atlas
	portrait.material.set_shader_parameter("region_start",Vector2.ZERO if single else Vector2(cell)*.5)
	portrait.material.set_shader_parameter("region_size",Vector2.ONE if single else Vector2.ONE*.5)
	portrait.material.set_shader_parameter("bob",Vector2.ZERO)
	dialogue_source=text
	dialogue_text=ControlPrompts.plain(text)
	page_index=0
	full_text=dialogue_text
	dialogue_label.text=_dialogue_markup()
	dialogue_label.visible_characters=0
	char_count=0
	text_clock=0
	radio_idle=0
	open_grace=0.28
	dialogue_layout_width=-1
	bubble_position_ready=false
	bubble_slot=-1
	bubble_leaving=false
	dialogue_panel.scale=Vector2.ONE
	_reflow_dialogue()
	dialogue_panel.show()
	dialogue_panel.modulate.a=0
	if talk_tween: talk_tween.kill()
	talk_tween=create_tween()
	talk_tween.tween_property(dialogue_panel,"modulate:a",1.0,.18)
	_position_dialogue()

func _reflow_dialogue() -> void:
	var width:=minf(440,size.x-24)
	if size.x>size.y*1.5 and size.y<650: width=minf(width,size.x*.40)
	var layout_key:=Vector2(width,size.y)
	if dialogue_panel.get_meta("layout_key",Vector2.ZERO)==layout_key and dialogue_layout_width==width: return
	dialogue_panel.set_meta("layout_key",layout_key)
	dialogue_layout_width=width
	dialogue_panel.size.x=width
	var compact:=width<420
	var avatar_size:=60.0 if compact else 76.0
	var left:=102.0 if compact else 120.0
	portrait.position=Vector2(18,16)
	portrait.size=Vector2.ONE*avatar_size
	dialogue_panel.portrait_center=portrait.position+portrait.size*.5
	dialogue_panel.portrait_radius=avatar_size*.5+3
	speaker_label.position=Vector2(12,portrait.position.y+avatar_size+8)
	var name_size:=14 if compact else 15
	var name_width:=left-32
	var name_height:=ceilf(bold.get_multiline_string_size(speaker_label.text,HORIZONTAL_ALIGNMENT_CENTER,name_width,name_size).y)+1
	speaker_label.size=Vector2(name_width,name_height)
	speaker_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	speaker_label.add_theme_font_size_override("font_size",name_size)
	dialogue_label.position=Vector2(left,18)
	dialogue_label.size.x=width-left-20
	var max_height:=maxf(140,size.y*.40)
	dialogue_font_size=19
	while dialogue_font_size>15 and font.get_multiline_string_size(dialogue_text,HORIZONTAL_ALIGNMENT_LEFT,dialogue_label.size.x,dialogue_font_size).y+36>max_height:
		dialogue_font_size-=1
	dialogue_label.add_theme_font_size_override("normal_font_size",dialogue_font_size)
	dialogue_label.add_theme_font_size_override("bold_font_size",dialogue_font_size)
	dialogue_pages.assign([dialogue_text])
	page_index=0
	full_text=dialogue_text
	dialogue_label.text=_dialogue_markup()
	_resize_dialogue()
	dialogue_label.visible_characters=_visible_markup_count(char_count)

func _dialogue_markup() -> String:
	return ControlPrompts.format(dialogue_source,glyph_size(dialogue_font_size))

# Typing progress is counted on the plain words; glyphs take one character.
func _visible_markup_count(plain_count: int) -> int:
	if plain_count>=full_text.length(): return -1
	return dialogue_label.get_parsed_text().length()*plain_count/maxi(1,full_text.length())

func _pause_button(caption: String, action: Callable) -> Button:
	var button:=Button.new()
	pause_panel.add_child(button)
	button.text=caption
	# Selection is drawn by select_pause_choice so keyboard, pad and pointer agree.
	button.focus_mode=Control.FOCUS_NONE
	button.add_theme_font_override("font",bold)
	button.add_theme_font_size_override("font_size",19)
	for colour in ["font_color","font_hover_color","font_pressed_color"]: button.add_theme_color_override(colour,INK)
	button.add_theme_stylebox_override("hover",style(Color("f5c79c"),16,false))
	button.add_theme_stylebox_override("pressed",style(Color("d9705d"),16,false))
	button.pressed.connect(action)
	return button

func select_pause_choice(resume: bool) -> void:
	pause_resume_selected=resume
	resume_button.add_theme_stylebox_override("normal",style(ORANGE if resume else Color("d0e8ef"),16,false))
	menu_button.add_theme_stylebox_override("normal",style(Color("d0e8ef") if resume else ORANGE,16,false))

func refresh_sound_button() -> void:
	if not sound_button: return
	var muted: bool=game!=null and game.sound_muted
	sound_button.text="Off" if muted else "On"
	sound_button.add_theme_stylebox_override("normal",style(Color("c9dce3") if muted else TEAL,14,false))

# Re-render every control reminder after the input device changes.
func refresh_controls() -> void:
	var g:=func(action: String) -> String: return ControlPrompts.glyph(action,glyph_size(18))
	var lines: Array[String]=[]
	if ControlPrompts.mode==ControlPrompts.Mode.GAMEPAD:
		lines=["Left stick     Drive toward that side of the screen","Right stick     Aim and spray",g.call("jump")+"  hold, release     A springy little hop",g.call("brake")+"     Brake / brace against the hose",g.call("interact")+"     Extend / retract ladder",g.call("jump")+"     Say hello / continue a conversation",g.call("map")+"     Open the town map","Park by a hydrant to refill","Select     Recover at the station","","Start     Resume  ·  Left / right choose, "+g.call("jump")+" confirms"]
	else:
		lines=["WASD     Drive toward that side of the screen","Mouse + click     Aim and spray","Arrow keys     Directional spray","Hold Space, release     A springy little hop","Shift     Brake / brace against the hose","E     Extend / retract ladder","Space / Enter     Continue a conversation","Space / click a neighbour     Say hello","Tab     Open the town map","Park by a hydrant to refill","M     Music on / off","F     Full screen on / off","","Esc     Resume  ·  Arrows choose, Enter confirms"]
	pause_help.text="\n".join(lines)
	var f:=func(action: String) -> String: return ControlPrompts.glyph(action,glyph_size(12))
	if ControlPrompts.mode==ControlPrompts.Mode.GAMEPAD:
		footer.text="LEFT STICK drive   ·   RIGHT STICK hose   ·   %s hop / talk   ·   %s ladder   ·   %s brace   ·   START help" % [f.call("jump"),f.call("interact"),f.call("brake")]
	else:
		footer.text="WASD drive   ·   CLICK hose   ·   E ladder   ·   SPACE hop / talk   ·   ESC help"
	_refresh_prompt()
	if not dialogue_source.is_empty():
		var finished:=char_count>=full_text.length()
		dialogue_text=ControlPrompts.plain(dialogue_source)
		full_text=dialogue_text
		dialogue_label.text=_dialogue_markup()
		dialogue_layout_width=-1
		dialogue_panel.set_meta("layout_key",Vector2.ZERO)
		char_count=full_text.length() if finished else mini(char_count,full_text.length())
		dialogue_label.visible_characters=_visible_markup_count(char_count)

var prompt_source:=""
# Messages may contain "{action}" tokens, resolved for the active device.
func set_prompt(text: String) -> void:
	if text==prompt_source: return
	prompt_source=text
	_refresh_prompt()

func _refresh_prompt() -> void:
	prompt_label.text=ControlPrompts.plain(prompt_source)
	prompt_rich.text=ControlPrompts.format(prompt_source,glyph_size(15))

func _resize_dialogue() -> void:
	var text_height:=float(dialogue_label.get_content_height())
	if text_height<=0: text_height=font.get_multiline_string_size(full_text,HORIZONTAL_ALIGNMENT_LEFT,dialogue_label.size.x,dialogue_font_size).y
	dialogue_label.size.y=text_height
	dialogue_label.position.y=18
	var content_bottom:=maxf(speaker_label.position.y+speaker_label.size.y,18+text_height)
	# Short replies share the portrait's height; balance that space above and
	# below the words instead of leaving a large empty area beneath them.
	if text_height<=font.get_height(dialogue_font_size)*2:
		dialogue_label.position.y+=(content_bottom-18-text_height)*.5
	dialogue_panel.size.y=content_bottom+16
	if game.travel and game.travel.race.challenge and game.travel.race.challenge.offering:
		dialogue_panel.size.y+=82 # Choice buttons and their selection hint.
		game.travel.race.challenge.layout_offer()
	continue_label.position=Vector2(18,dialogue_panel.size.y-24-(58 if game.travel and game.travel.race.challenge.offering else 0))
	continue_label.size=Vector2(dialogue_panel.size.x-36,18)

func _truck_bounds() -> Rect2:
	# Cover the cab, body and wheels in their interpolated rendered position.
	var transform: Transform3D=game.truck.get_global_transform_interpolated()
	var bounds:=Rect2(game.camera.unproject_position(transform.origin),Vector2.ZERO)
	for x in [-1.45,1.45]:
		for y in [-.85,2.7]:
			for z in [-2.7,2.7]:
				bounds=bounds.expand(game.camera.unproject_position(transform*Vector3(x,y,z)))
	return bounds

func truck_screen_rect() -> Rect2:
	return _truck_bounds().grow(SCENE_MARGIN)

func _scenery_bounds() -> Rect2:
	return game.camera_framing.screen_rect(game.camera,game.truck.get_global_transform_interpolated().origin)

func conversation_subject_rect() -> Rect2:
	# Keep framing the same person while the camera eases out after speech.
	# Merging an empty rectangle here included the screen origin in the frame.
	var actor: Node3D=game.dialogue_actor if is_instance_valid(game.dialogue_actor) else game.camera_subject
	if not is_instance_valid(actor): return truck_screen_rect()
	var rect: Rect2=game.npc_screen_rect(actor)
	var scenery:=_scenery_bounds()
	return (rect.merge(scenery) if scenery.has_area() else rect).grow(SCENE_MARGIN)

# Finds where the balloon fits, and how far the scene must move down for it.
# It first slides sideways or sits beside the speaker, since panning the view
# is far more noticeable. With free_pan off the present framing is final.
# magnify previews another lens without touching the camera.
func plan_dialogue(head: Vector3, free_pan: bool=false, magnify: float=1.0) -> Dictionary:
	var card:=dialogue_panel.size
	var view:=get_viewport_rect().size
	var low:=Vector2(12,76)
	var high:=Vector2(maxf(low.x,view.x-card.x-12),maxf(low.y,view.y-card.y-12))
	var screen: Vector2=game.camera.unproject_position(head)
	# The truck, the speaker and any mission scenery each stay uncovered.
	# Taken separately, the gaps between them remain usable.
	var obstacles: Array[Rect2]=[_truck_bounds(),game.npc_screen_rect(game.dialogue_actor) if game.dialogue_actor else Rect2(screen-Vector2(8,8),Vector2(16,16))]
	if game.dialogue_actor:
		var scenery:=_scenery_bounds()
		if scenery.has_area(): obstacles.append(scenery)
	var awards: RaceAwards=game.travel.race.challenge.awards
	if awards.active and awards.won and awards.placed: obstacles.append(awards.podium_screen_rect(game.camera))
	var shift: float=-game.camera.v_offset*game.pixels_per_unit() if free_pan else 0.0
	var centre:=view*.5
	screen=centre+(screen+Vector2(0,shift)-centre)*magnify
	var lowest:=0.0
	for i in obstacles.size():
		obstacles[i]=Rect2(centre+(obstacles[i].position+Vector2(0,shift)-centre)*magnify,obstacles[i].size*magnify).grow(SCENE_MARGIN)
		lowest=maxf(lowest,obstacles[i].end.y)
	var truck_rect:=obstacles[0]
	var subject:=obstacles[1]
	var room:=maxf(0,view.y-22-lowest) if free_pan else 0.0
	var centred:=screen.x-card.x*.5
	var candidates: Array[Vector2]=[]
	# Above the speaker: centred, or slid along until the tail nears a corner.
	for x in [centred,screen.x-TAIL_INSET,screen.x-card.x+TAIL_INSET,truck_rect.end.x+2,truck_rect.position.x-card.x-2]:
		var left:=clampf(x,low.x,high.x)
		var bottom:=screen.y-22
		for obstacle in obstacles:
			if left<obstacle.end.x and left+card.x>obstacle.position.x: bottom=minf(bottom,obstacle.position.y-2)
		candidates.append(Vector2(left,bottom-card.y))
	# Beside the speaker, level with the head or just clear of the truck.
	for x in [subject.end.x+TAIL_GAP,subject.position.x-card.x-TAIL_GAP]:
		for y in [screen.y-card.y*.55,truck_rect.position.y-card.y-2,truck_rect.end.y+2]:
			candidates.append(Vector2(x,clampf(y,maxf(low.y,screen.y-card.y+30),minf(high.y,screen.y-30)) if screen.y-30>low.y else low.y))
	# Below them, past whatever stands in the way.
	for x in [centred,truck_rect.end.x+2,truck_rect.position.x-card.x-2]:
		var left:=clampf(x,low.x,high.x)
		var top:=subject.end.y+8
		for obstacle in obstacles:
			if left<obstacle.end.x and left+card.x>obstacle.position.x: top=maxf(top,obstacle.end.y+8)
		candidates.append(Vector2(left,top))
	for corner in [Vector2(low.x,high.y),high,low,Vector2(high.x,low.y)]: candidates.append(corner)
	var best:=Vector2.ZERO
	var best_score:=INF
	var best_pan:=0.0
	var slot:=0
	for i in candidates.size():
		var pan:=clampf(low.y-candidates[i].y,0,room) if i<5 else 0.0
		var rect:=Rect2((candidates[i]+Vector2(0,pan)).clamp(low,high),card)
		var anchor:=screen+Vector2(0,pan)
		var gap:=anchor.distance_to(anchor.clamp(rect.position,rect.end))
		var score: float=pan*PAN_COST+gap+maxf(0,gap-60)*1.5+absf(rect.get_center().x-anchor.x)*.1+i
		# Hysteresis stops tiny changes in the camera from swapping the edge.
		if bubble_position_ready and i==bubble_slot: score-=60
		for k in obstacles.size():
			var covered:=rect.intersection(Rect2(obstacles[k].position+Vector2(0,pan),obstacles[k].size)).get_area()
			if covered>0: score+=(10000 if k==0 else 5000)+covered
		if score<best_score:
			best_score=score
			best=rect.position
			best_pan=pan
			slot=i
	return {"position":best,"slot":slot,"screen":screen,"pan":best_pan,"clear":best_score<4000}

# Where the balloon belongs once the camera has come to rest. The balloon eases
# towards it, so looking a few times a second is plenty.
func _settled_placement(head: Vector3, dt: float) -> Dictionary:
	settled_clock-=dt
	if settled_clock<=0 or dt<=0 or not bubble_position_ready:
		settled_clock=.1
		var saved: Dictionary=game._with_settled_conversation_camera()
		settled_plan=plan_dialogue(head)
		game._restore_conversation_camera(saved)
	return settled_plan

func _position_dialogue(dt: float = 0.0) -> void:
	_reflow_dialogue()
	_resize_dialogue()
	if dialogue_panel.phone_mode:
		bubble_leaving=false
		dialogue_panel.scale=Vector2.ONE
		dialogue_panel.pivot_offset=Vector2.ZERO
		var phone_position:=size-dialogue_panel.size-Vector2(26,120)
		if touch_portrait: phone_position=Vector2((size.x-dialogue_panel.size.x)*.5,size.y-dialogue_panel.size.y-86)
		elif touch_mode: phone_position=Vector2(size.x-dialogue_panel.size.x-18,80)
		_move_dialogue(phone_position,-1,dt)
		dialogue_panel.tail_tip=_phone_center()-Vector2(0,27)-dialogue_panel.position
		dialogue_panel.queue_redraw()
		return
	var actor: Node3D=game.dialogue_actor if is_instance_valid(game.dialogue_actor) else game.truck
	var head: Vector3=actor.global_position+Vector3.UP*(2.85 if game.dialogue_actor else 3.4)
	var live_screen: Vector2=game.camera.unproject_position(head)
	var card:=dialogue_panel.size
	var view:=get_viewport_rect().size
	var awards: RaceAwards=game.travel.race.challenge.awards
	var use_settled: bool=game.is_processing() and is_instance_valid(game.dialogue_actor) and not awards.active
	var live_mix:=1.0
	if use_settled:
		var separation: float=game.truck.get_global_transform_interpolated().origin.distance_to(actor.global_position)
		live_mix=0.0 if game.dialogue_control.interrupting else smoothstep(game.TALK_FULL_RADIUS,16.0,separation)
	var placement: Dictionary
	if live_mix<=0.0: placement=_settled_placement(head,dt)
	elif live_mix>=1.0:
		placement=plan_dialogue(head)
	else:
		var live_placement:=plan_dialogue(head)
		var settled_placement:=_settled_placement(head,dt)
		placement={
			"position":(settled_placement.position as Vector2).lerp(live_placement.position,live_mix),
			"slot":live_placement.slot if live_mix>.5 else settled_placement.slot,
			"screen":(settled_placement.screen as Vector2).lerp(live_placement.screen,live_mix),
		}
	var best: Vector2=placement.position
	var slot: int=placement.slot
	var anchor_screen: Vector2=placement.screen
	var departure:=0.0 if game.dialogue_control.interrupting else SpeechFrame.departure_blend(anchor_screen,view)
	if departure>.001:
		if not bubble_leaving:
			bubble_exit_offset=(dialogue_panel.position if bubble_position_ready else best)-live_screen
			bubble_leaving=true
		# A speaker may simply stand near the edge while the truck waits. Settle
		# into the clear spot all the same, less and less as they really leave.
		bubble_exit_offset=bubble_exit_offset.lerp(best-live_screen,(1-departure)*(1-exp(-8*dt)))
		# Retain the bubble's relation to its speaker as both leave the view.
		# Re-running edge placement here would pin it on-screen or swap sides.
		best=best.lerp(live_screen+bubble_exit_offset,departure)
		slot=bubble_slot if bubble_position_ready else slot
	else: bubble_leaving=false
	var target_scale:=lerpf(1,.45,departure)
	dialogue_panel.pivot_offset=card*.5
	dialogue_panel.scale=Vector2.ONE*(target_scale if dt<=0 else lerpf(dialogue_panel.scale.x,target_scale,1-exp(-9*dt)))
	_move_dialogue(best,slot,dt)
	dialogue_panel.tail_tip=dialogue_panel.get_global_transform().affine_inverse()*live_screen
	dialogue_panel.queue_redraw()

func dialogue_has_left_view() -> bool:
	return not get_viewport_rect().intersects(dialogue_panel.get_global_rect().grow(40))

func dialogue_dock_position() -> Vector2:
	return Vector2((size.x-dialogue_panel.size.x)*.5,maxf(80,size.y-dialogue_panel.size.y-44))

func _move_dialogue(target: Vector2, slot: int, dt: float) -> void:
	if not bubble_position_ready:
		# A newly appearing card fades in at its anchor, without flying across town.
		bubble_position_ready=true
		bubble_slot=slot
		bubble_follow_target=target
		dialogue_panel.position=target
		bubble_move_elapsed=BUBBLE_MOVE_TIME
		return
	if slot!=bubble_slot:
		bubble_slot=slot
		bubble_move_from=dialogue_panel.position
		bubble_follow_target=target
		bubble_move_elapsed=0
	# Follow ordinary camera/speaker motion gently as well as slot changes.
	bubble_follow_target=bubble_follow_target.lerp(target,1-exp(-6*dt))
	if bubble_move_elapsed<BUBBLE_MOVE_TIME:
		bubble_move_elapsed=minf(BUBBLE_MOVE_TIME,bubble_move_elapsed+dt)
		var t:=bubble_move_elapsed/BUBBLE_MOVE_TIME
		dialogue_panel.position=bubble_move_from.lerp(bubble_follow_target,t*t*(3-2*t))
	else:
		dialogue_panel.position=dialogue_panel.position.lerp(bubble_follow_target,1-exp(-7*dt))

func advance_text() -> bool:
	var revealed:=dialogue_label.visible_characters<0 or dialogue_label.visible_characters>=dialogue_label.get_total_character_count()
	if char_count<full_text.length() and not revealed:
		dialogue_label.visible_characters=-1
		char_count=full_text.length()
		open_grace=0.0
		return false
	# Prevent an accidental Space/click right as an auto-triggered bubble pops
	# in from immediately dismissing it before the player sees it.
	if open_grace>0.0:
		open_grace=0.0
		dialogue_label.visible_characters=-1
		char_count=full_text.length()
		return false
	return true

func _process(dt: float) -> void:
	if not game or not game.truck: return
	_layout_viewport()
	if not game.paused: time+=dt
	shown_water=lerpf(shown_water,game.truck.water/game.truck.tank_capacity,1-exp(-8*dt))
	if not game.paused:
		water_activity=lerpf(water_activity,1.0 if game.truck.spraying or game.refill_hose.active else 0.0,1-exp(-10*dt))
		water_empty_time=maxf(0,water_empty_time-dt)
		var empty_strength:=sin(PI*clampf(water_empty_time/.45,0,1))
		water_gauge_scale=1+.025*water_activity*(.5+.5*sin(time*TAU*2.1))+.065*empty_strength
		water_gauge_offset=Vector2(sin(time*48)*3.5,sin(time*61)*1.2)*empty_strength
	var cinematic: bool=(game.intro!=null and game.intro.active) or (game.travel!=null and game.travel.active)
	_update_water_entrance(dt)
	prompt_panel.visible=not cinematic and not prompt_source.is_empty() and not game.dialogue_active and not game.paused
	toast_panel.visible=not cinematic and not toast_label.text.is_empty() and not game.paused and not game.dialogue_active
	footer.visible=not cinematic and not touch_mode and not game.paused and not game.dialogue_active and game.elapsed<28
	if game.paused: dialogue_panel.hide()
	elif game.dialogue_active: dialogue_panel.show()
	if dialogue_panel.visible and not game.paused:
		open_grace=maxf(0.0,open_grace-dt)
		_position_dialogue(dt)
		text_clock-=dt
		while char_count<full_text.length() and text_clock<=0:
			var ch:=full_text[char_count]
			char_count+=1
			dialogue_label.visible_characters=_visible_markup_count(char_count)
			var delay:=.026 if ch not in ".!? ," else .09
			if ch in ".!?": delay=.22
			text_clock+=delay/TEXT_SPEED
			if char_count%2==0 and ch!=" ": _speak()
		var talking:=char_count<full_text.length()
		portrait.material.set_shader_parameter("bob",Vector2(sin(time*8)*.004,sin(time*10)*.008) if talking else Vector2.ZERO)
		portrait.material.set_shader_parameter("tilt",sin(time*7)*.010 if talking else 0.0)
		continue_label.visible=game.dialogue_control.interrupting and game.travel.race.challenge.offering
		continue_label.text="Left / right choose  ·  any other button confirms" if game.travel.race.challenge.offering else ""
		if not talking and auto_close_delay>=0:
			radio_idle+=dt
			if radio_idle>auto_close_delay and advance_text(): game.end_dialogue()
	# A settled gauge looks the same every frame, so keep its drawing until
	# the water or layout changes.
	var warning: float=time if game.truck.water<20 else 0.0
	var picture: Array=[size,touch_mode,snappedf(shown_water,.0005),snappedf(water_gauge_scale,.0005),water_gauge_offset,water_entrance_scale,warning]
	if picture!=drawn_picture:
		drawn_picture=picture
		gauge.queue_redraw()
	var overlay: Array=[size,touch_mode,touch_portrait,game.paused,cinematic,_overlay_animates()]
	if overlay[-1] or overlay!=drawn_overlay:
		drawn_overlay=overlay
		queue_redraw()

func _overlay_animates() -> bool:
	return map_open or game.phone_ringing() or (game.dialogue_active and dialogue_panel.phone_mode) or game.navigation_active() or (game.truck.mouse_aiming and not touch_mode)

func on_empty_spray() -> void:
	water_empty_time=.45

func reset_water_entrance() -> void:
	water_entrance_clock=0
	water_entrance_scale=0
	if gauge: gauge.queue_redraw()

static func water_entrance_ease(progress: float) -> float:
	if progress<=0: return 0
	if progress>=1: return 1
	var back:=progress-1
	# Ease-out back: a brief 7% overshoot, then a soft settle at full size.
	return 1+2.4*back*back*back+1.4*back*back

func _update_water_entrance(dt: float) -> void:
	if game.loading or game.in_main_menu:
		reset_water_entrance()
		return
	if game.intro and game.intro.active:
		water_entrance_clock=maxf(0,game.intro.clock/PlayMatTravel.INTRO_PACE-(TownIntro.PLAY_SECONDS-WATER_ENTRANCE_LEAD))
	elif game.travel and game.travel.active:
		water_entrance_clock=maxf(0,game.travel.clock-(game.travel.duration-WATER_ENTRANCE_LEAD))
	elif not game.paused:
		water_entrance_clock+=dt
	water_entrance_clock=minf(WATER_ENTRANCE_SECONDS,water_entrance_clock)
	water_entrance_scale=water_entrance_ease(water_entrance_clock/WATER_ENTRANCE_SECONDS)

func _layout_viewport() -> void:
	if not OS.has_feature("web") and get_window().size!=last_window_size:
		last_window_size=get_window().size
		get_window().content_scale_size=WebControls.logical_size(Vector2(last_window_size))
		get_window().content_scale_aspect=Window.CONTENT_SCALE_ASPECT_EXPAND
	pause_title.visible=not touch_mode
	pause_help.visible=not touch_mode
	var has_blend: bool=game.toy_blending!=null
	pause_panel.size=Vector2(330,206 if has_blend else 148) if touch_mode else Vector2(548,668)
	if sound_label and sound_button:
		sound_label.position=Vector2(22,150 if has_blend else 93) if touch_mode else Vector2(38,540)
		sound_label.size=Vector2(115,32) if touch_mode else Vector2(180,32)
		sound_button.position=Vector2(143,142 if has_blend else 84) if touch_mode else Vector2(245,530)
		sound_button.size=Vector2(165,46) if touch_mode else Vector2(265,44)
	resume_button.position=Vector2(18,18) if touch_mode else Vector2(38,592)
	resume_button.size=Vector2(141,60) if touch_mode else Vector2(228,54)
	menu_button.position=Vector2(171,18) if touch_mode else Vector2(282,592)
	menu_button.size=resume_button.size
	if main_menu.visible:
		var title_size:=int(clampf(size.x*.125,38,112))
		for i in menu_titles.size():
			var title:=menu_titles[i]
			title.add_theme_font_size_override("font_size",title_size)
			title.size=Vector2(size.x,title_size*1.3)
			title.position=Vector2(0,size.y*.5-title_size*1.55)+Vector2.ONE*title_size*.045*(2-i)
		menu_start.size=Vector2(220,60)
		menu_start.position=Vector2((size.x-220)*.5,size.y*.5+24)
		menu_hint.text="" if touch_mode else "Press A or Start" if ControlPrompts.mode==ControlPrompts.Mode.GAMEPAD else "Press Enter or Space"
		menu_hint.size=Vector2(size.x,24)
		menu_hint.position=Vector2(0,menu_start.position.y+78)
	prompt_panel.size.x=minf(540,size.x-32)
	prompt_label.size.x=prompt_panel.size.x-32
	prompt_rich.size.x=prompt_panel.size.x-32
	prompt_panel.position=Vector2((size.x-prompt_panel.size.x)*.5,size.y-93)
	toast_panel.size.x=minf(560,size.x-24)
	toast_label.size.x=toast_panel.size.x-30
	toast_label.add_theme_font_size_override("font_size",13 if touch_mode else 16)
	toast_panel.position=Vector2((size.x-toast_panel.size.x)*.5,125 if game.travel and game.travel.in_race else (85 if touch_mode else 109))
	footer.position=Vector2((size.x-footer.size.x)*.5,size.y-35)
	var pause_scale:=minf(1,minf((size.x-32)/pause_panel.size.x,(size.y-32)/pause_panel.size.y))
	pause_panel.scale=Vector2.ONE*pause_scale
	pause_panel.position=(size-pause_panel.size*pause_scale)*.5

func _speak() -> void:
	if syllables.is_empty() or voice.playing or DisplayServer.get_name()=="headless": return
	var pitches: Dictionary={"DISPATCH":1.04,"MAYA":1.16,"LEO":0.86,"JUNE":1.08,"OLIVER":.96,"ROWAN":.92,"KIT":1.12,"SAMI":.86,"NORA":1.08,"ELSA":1.15,"BRAM":0.82,"ASTRID":1.10,"TORSTEN":0.88}
	voice.pitch_scale=float(pitches.get(speaker_key,1.0))*voice_random.randf_range(.96,1.04)
	voice.stream=syllables[voice_random.randi_range(0,syllables.size()-1)]
	voice.play()

func _make_syllables() -> void:
	# Baked voiced harmonics have continuous phase and soft attack/release.
	# Never restart a playing syllable: cutting its waveform caused clicks.
	for i in 3: syllables.append(load("res://assets/audio/town/voice_%d.wav" % i))

func _draw() -> void:
	if not game or not game.truck: return
	if (game.intro and game.intro.active) or (game.travel and game.travel.active): return
	if not game.paused:
		# Only the full town map (Tab / north button); no always-on minimap.
		if map_open: _draw_map()
		if game.phone_ringing() or (game.dialogue_active and dialogue_panel.phone_mode):
			var phone_center:=_phone_center()
			var ring: bool=game.phone_ringing()
			var shake:=sin(time*43)*(.35+.65*pow(.5+.5*sin(time*8),2)) if ring else 0.0
			draw_set_transform(phone_center+Vector2(shake*2,0),shake*.13)
			draw_circle(Vector2(0,3),29,Color(INK,.2),true,-1,true)
			draw_circle(Vector2.ZERO,29,INK,true,-1,true)
			draw_circle(Vector2.ZERO,25,PAPER,true,-1,true)
			SpeechFrame.draw_phone(self,Vector2.ZERO,.75,time,ring or char_count<full_text.length())
			draw_set_transform(Vector2.ZERO)
		if game.navigation_active() and game.truck.global_position.distance_to(game.objective())>9:
			_draw_navigation()
		# Keyboard and touch aiming read from the water itself; only the mouse
		# gets a reticle while it is the active aiming device.
		if game.truck.mouse_aiming and not touch_mode:
			var target: Vector2=game.camera.unproject_position(game.truck.aim_point)
			draw_arc(target,8,0,TAU,32,Color(PAPER,.85),1.8,true)
			draw_circle(target,2,TEAL)
	if game.paused: draw_rect(Rect2(Vector2.ZERO,size),Color(.10,.20,.27,.3))

func _phone_center() -> Vector2:
	if touch_portrait: return Vector2(size.x-52,size.y-40)
	if touch_mode:
		return Vector2(size.x-52,80+dialogue_panel.size.y+51)
	return get_viewport_rect().size-Vector2(66,76)

func _draw_water(canvas: Control) -> void:
	if water_entrance_scale<=.001: return
	var center:=Vector2(size.x*.5,45)+water_gauge_offset
	var gauge_scale:=minf(1,(size.x-148)/344) if touch_mode else 1.0
	canvas.draw_set_transform(center,0,Vector2.ONE*gauge_scale*water_gauge_scale*water_entrance_scale)
	center=Vector2.ZERO
	var rect:=Rect2(center+Vector2(-172,-25),Vector2(344,50))
	canvas.draw_style_box(style(PAPER,24),rect)
	var inside:=Rect2(center+Vector2(-115,-13),Vector2(264,26))
	canvas.draw_style_box(style(Color("284654"),12,false),inside)
	var fill:=inside.grow(-4)
	fill.size.x*=clampf(shown_water,0,1)
	if fill.size.x>.5:
		var s:=style(TEAL,7,false)
		s.set_border_width_all(0)
		canvas.draw_style_box(s,fill)
		var shine:=fill.grow(-3)
		shine.size.y=4
		if shine.size.x>0: canvas.draw_line(shine.position+Vector2(0,2),shine.position+Vector2(shine.size.x,2),Color("b8eef2"),3,true)
	var drop_center:=center+Vector2(-144,0)
	canvas.draw_circle(drop_center,18,INK,true,-1,true)
	_drop(canvas,drop_center,12,Color("92e0ea") if shown_water>.15 else ORANGE)
	if game.truck.water<20:
		canvas.draw_arc(drop_center,21,-PI/2,PI*1.5,40,Color(ORANGE,.5+sin(time*4)*.25),2,true)

	canvas.draw_set_transform(Vector2.ZERO)

func _draw_navigation() -> void:
	var screen: Vector2=game.camera.unproject_position(game.objective()+Vector3.UP*1.6)
	var origin:=size*Vector2(.5,.46)
	var dir: Vector2=(screen-origin).normalized()
	var pos:=origin+dir*185
	if screen.distance_to(origin)<205: pos=screen-dir*32
	var side:=Vector2(-dir.y,dir.x)
	pos+=dir*sin(time*2.8)*3
	var outline:=PackedVector2Array([pos+dir*18,pos-dir*12+side*12,pos-dir*12-side*12])
	draw_colored_polygon(outline,INK)
	var arrow:=PackedVector2Array([pos+dir*13,pos-dir*8+side*8,pos-dir*8-side*8])
	draw_colored_polygon(arrow,ORANGE)
	draw_line(pos+dir*9,pos-dir*1,Color("ffd0c0"),2,true)

func _drop(canvas: Control, pos: Vector2, radius: float, color: Color) -> void:
	canvas.draw_texture_rect(WATER_DROP,Rect2(pos-Vector2.ONE*radius,Vector2.ONE*radius*2),false,color)

func _draw_map() -> void:
	if game.travel and game.travel.in_race:
		_draw_race_map()
		return
	if game.travel and game.travel.in_winter:
		_draw_winter_map()
		return
	var center:=Vector2(126,size.y-126)
	var r:=84.0
	if touch_mode: center=Vector2(92,166); r=62
	if map_open: center=size*.5; r=minf(280,minf(size.x,size.y)*.38)
	draw_circle(center+Vector2(0,7),r+15,Color(INK,.25))
	draw_circle(center,r+16,INK)
	draw_circle(center,r+12,PAPER)
	draw_circle(center,r+7,Color("73a9b7"))
	draw_circle(center,r+3,INK)
	draw_circle(center,r,Color("a8cbb9"))
	for a in [0.0,PI/2,PI,PI*1.5]:
		var rivet:=center+Vector2(cos(a),sin(a))*(r+10)
		draw_circle(rivet,3,INK)
		draw_circle(rivet+Vector2(-.6,-.6),1,PAPER)
	var s:=r/92
	for x in [-36,0,36]:
		for axis in 2:
			var start:=Vector2(x,-79) if axis==0 else Vector2(-79,x)
			var end:=Vector2(x,79) if axis==0 else Vector2(79,x)
			draw_line(center+start.rotated(.50)*s,center+end.rotated(.50)*s,Color("587c87"),9*s,true)
			draw_line(center+start.rotated(.50)*s,center+end.rotated(.50)*s,PAPER,5*s,true)
	for p in [Vector2(-15,13),Vector2(18,19),Vector2(19,-20),Vector2(-19,-20),Vector2(49,18),Vector2(-48,18),Vector2(18,49),Vector2(-19,49),Vector2(-49,-22)]:
		var at: Vector2=center+p.rotated(.5)*s
		draw_style_box(style(Color("6e9290"),2,false),Rect2(at-Vector2(4,3)*s,Vector2(8,6)*s))
	for h in game.town.hydrants:
		var at: Vector2=center+Vector2(h.x,h.z).rotated(.5)*s
		draw_circle(at,3.5*s,INK)
		draw_circle(at,2*s,Color("80e0ed"))
	if game.navigation_active():
		var at: Vector2=center+Vector2(game.objective().x,game.objective().z).rotated(.5)*s
		draw_circle(at,(7+sin(time*3))*s,Color(ORANGE,.25))
		draw_circle(at,4.5*s,ORANGE)
	for job in [TownLayout.DOG,TownLayout.POOL]: draw_circle(center+Vector2(job.x,job.z).rotated(.5)*s,3*s,Color("a17099"))
	if game.railway:
		var rail_a:=center+Vector2(-68,NorthlineRailway.TRACK_Z).rotated(.5)*s
		var rail_b:=center+Vector2(68,NorthlineRailway.TRACK_Z).rotated(.5)*s
		draw_line(rail_a,rail_b,INK,2*s,true)
		var train: Vector3=game.railway.engine.position
		draw_circle(center+Vector2(train.x,train.z).rotated(.5)*s,4*s,ORANGE)
	if game.ramps:
		for ramp in game.ramps.ramps:
			var at: Vector2=center+Vector2(ramp.position.x,ramp.position.z).rotated(.5)*s
			draw_line(at+Vector2(-3,2)*s,at+Vector2(3,-2)*s,ORANGE,2*s,true)
	var player: Vector2=center+(Vector2(game.truck.position.x,game.truck.position.z).rotated(.5)*s).limit_length(r-7)
	var dir:=Vector2(-sin(game.truck.heading),-cos(game.truck.heading)).rotated(.5)
	var side:=Vector2(-dir.y,dir.x)
	draw_circle(player,8,INK)
	draw_colored_polygon(PackedVector2Array([player+dir*7,player-dir*4+side*4,player-dir*2,player-dir*4-side*4]),PAPER)
	# Small compass tab is part of the frame rather than a floating label.
	var north:=center+Vector2(0,-1).rotated(.5)*(r+15)
	draw_style_box(style(INK,7,false),Rect2(north-Vector2(14,12),Vector2(28,24)))
	draw_string(bold,north+Vector2(-5,5),"N",HORIZONTAL_ALIGNMENT_LEFT,-1,12,PAPER)
	# Mark the east road signpost leading to Frostpine Hollow.
	var east_exit:=center+Vector2(79,0).rotated(.5)*s
	draw_circle(east_exit,5.5*s,Color("6bb8d9"))
	draw_circle(east_exit,3.0*s,Color("eff9fd"))

func _draw_winter_map() -> void:
	var center:=size*.5
	var r:=minf(280,minf(size.x,size.y)*.38)
	var s:=r/92
	draw_circle(center,r+12,INK)
	draw_circle(center,r+8,PAPER)
	draw_circle(center,r,Color("dcecf4"))
	var winter: ToyWinterVillage=game.travel.winter
	for seg in [[Vector2(-80,0),Vector2(56,0)],[Vector2(8,-38),Vector2(8,38)],[Vector2(-42,-36),Vector2(-42,36)],[Vector2(38,-34),Vector2(38,34)],[Vector2(-46,-34),Vector2(42,-34)],[Vector2(-46,34),Vector2(42,34)]]:
		draw_line(center+seg[0]*s,center+seg[1]*s,Color("587c87"),8*s,true)
		draw_line(center+seg[0]*s,center+seg[1]*s,PAPER,4.5*s,true)
	# Rink rectangle
	var rink_rect:=Rect2(center+(Vector2(ToyWinterVillage.RINK_CENTER.x,ToyWinterVillage.RINK_CENTER.z)-ToyWinterVillage.RINK_SIZE*.5)*s,ToyWinterVillage.RINK_SIZE*s)
	draw_rect(rink_rect,Color("8fd4ec") if winter.rink_done else Color("b8d5e4"))
	draw_rect(rink_rect,INK,false,2.0)
	# Mission markers
	var mission_points:=[
		[ToyWinterVillage.RINK_CENTER,winter.rink_done],
		[ToyWinterVillage.BONFIRE_POS,winter.bonfire_done],
		[ToyWinterVillage.OWL_TREE,winter.owl_rescued],
		[winter.sled.position if is_instance_valid(winter.sled) else ToyWinterVillage.SLED_START,winter.sled_done],
	]
	for item in mission_points:
		var pt: Vector3=item[0]
		draw_circle(center+Vector2(pt.x,pt.z)*s,4.5*s,Color("70b892") if item[1] else Color("d9765f"))
	for h in ToyWinterVillage.HYDRANT_POINTS:
		var at:=center+Vector2(h.x,h.z)*s
		draw_circle(at,3.5*s,INK)
		draw_circle(at,2.0*s,Color("80e0ed"))
	var p: Vector3=game.truck.global_position-ToyWinterVillage.ORIGIN
	draw_circle(center+Vector2(p.x,p.z)*s,6,ORANGE)
	draw_string(bold,center+Vector2(-86,-r-22),"FROSTPINE HOLLOW",HORIZONTAL_ALIGNMENT_LEFT,-1,18,PAPER)

func _draw_race_map() -> void:
	var center:=size*.5
	var r:=minf(280,minf(size.x,size.y)*.38)
	var s:=r/92
	draw_circle(center,r+12,INK)
	draw_circle(center,r+8,PAPER)
	draw_circle(center,r,Color("a8cbb9"))
	var circuit:=PackedVector2Array()
	for p in RaceCourse.points(): circuit.append(center+Vector2(p.x,p.z)*s)
	draw_polyline(circuit,Color("587c87"),13*s,true)
	draw_line(center+Vector2(0,-54)*s,center+Vector2(0,-80)*s,PAPER,7*s,true)
	var race: ToyRaceTrack=game.travel.race
	for i in 4:
		var gate: Vector2=center+ToyRaceTrack.GATES[i]*s
		draw_circle(gate,4*s,ORANGE if race.running and i==race.checkpoint else PAPER)
	for job in race.jobs:
		var point: Vector3=job.point
		draw_circle(center+Vector2(point.x,point.z)*s,4*s,Color("81b79a") if job.done else Color("a17099"))
	var p: Vector3=game.truck.global_position-ToyRaceTrack.ORIGIN
	draw_circle(center+Vector2(p.x,p.z)*s,6,ORANGE)
	draw_string(bold,center+Vector2(-62,-r-22),"RACE TRACK",HORIZONTAL_ALIGNMENT_LEFT,-1,18,PAPER)
