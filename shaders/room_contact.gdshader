shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled;
// The soft dark on the boards under each piece of the playroom set.
void fragment(){
	ALBEDO=COLOR.rgb;
	ALPHA=COLOR.a;
}
