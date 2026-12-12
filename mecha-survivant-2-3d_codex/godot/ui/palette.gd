extends RefCounted

static func style_button(button: Button, primary := false, compact := false) -> void:
	for key in ["normal", "hover", "pressed"]:
		var panel := StyleBoxFlat.new()
		panel.bg_color = Color("ffbc50") if primary else Color("102344")
		panel.border_color = Color("ffe6a1") if primary else Color("5397bc")
		if key == "hover":
			panel.bg_color = panel.bg_color.lightened(0.18)
			panel.border_color = Color.WHITE
		elif key == "pressed":
			panel.bg_color = panel.bg_color.darkened(0.18)
		panel.set_border_width_all(1)
		panel.border_width_left = 5
		panel.set_corner_radius_all(5)
		panel.content_margin_left = 5 if compact else 16
		panel.content_margin_right = 5 if compact else 16
		button.add_theme_stylebox_override(key, panel)
		button.add_theme_color_override("font_color" if key == "normal" else "font_" + key + "_color",
			Color("101a32") if primary else Color("e4faff"))
