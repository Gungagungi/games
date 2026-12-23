extends SceneTree
# À lancer avec scripts/check-eclipse.sh pour isoler la progression.
func _initialize():
	if not OS.has_environment("ECLIPSE_ISOLATED_TEST"):
		push_error("Utiliser scripts/check-eclipse.sh pour isoler les sauvegardes.")
		quit(1)
		return
	# Le pilote audio muet ne termine pas les lectures en mode accéléré.
	# Tester le fichier vocal séparément sans empiler les lectures.
	var audio = root.get_node("AudioManager")
	for directory in [audio.SFX_DIR,audio.MUSIC_DIR]:
		for filename in DirAccess.get_files_at(directory):
			audio._cache[filename.get_basename().get_basename()] = null
	change_scene_to_file("res://scenes/main.tscn")
	for i in 3: await process_frame
	var g = current_scene
	var gs = root.get_node("GameState")
	var progress = root.get_node("Progress")
	gs.touch_mode = true
	g.set_process(false)
	var v = g.village
	g._choose_view("waves")
	g._launch("waves",true)
	g.camera.follow(0)
	assert(g.camera.cockpit and not g.mech.visible and g.camera.fov == 72)
	var center = g.Cockpit.switch_at(root.get_visible_rect().size)
	var mouse = InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.position = center
	mouse.pressed = true
	assert(not g._panel_input(mouse))
	assert(g.mech.alive)
	g._panel_cursor = true
	mouse.position.x -= 100
	g._panel_input(mouse)
	mouse.position = center
	mouse.pressed = false
	g._panel_input(mouse)
	assert(g.mech.alive)
	mouse.pressed = true
	g._panel_input(mouse)
	mouse.pressed = false
	g._panel_input(mouse)
	assert(g.mech.alive and g.mech.pilot and g.mech.hp == 20 and not g.camera.cockpit)
	assert(g.mech.fire(g.mech.position+Vector3.FORWARD*10,.016).size()==1)
	g._back_to_title()
	await process_frame
	g._launch("waves",true)
	var touch = InputEventScreenTouch.new()
	touch.position = center
	touch.pressed = true
	g._panel_input(touch)
	touch.pressed = false
	g._panel_input(touch)
	assert(g.mech.alive and g.mech.pilot and g.mech.hp == 20 and not g.camera.cockpit)
	assert(g.mech.fire(g.mech.position+Vector3.FORWARD*10,.016).size()==1)
	print("OK cockpit souris et tactile")
	for inside in [false,true]:
		g._back_to_title()
		await process_frame
		g._launch("waves",inside)
		var key = InputEventKey.new()
		key.keycode = KEY_Y
		key.pressed = true
		g._unhandled_input(key)
		var pilot = g.mech.pilot
		assert(pilot and g.mech.hp==20 and not g.camera.cockpit and not g.mech.torso.visible)
		g.mech.hp = 7
		g._unhandled_input(key)
		assert(g.mech.hp==7 and g.mech.pilot==pilot)
		g.mech.step(.016)
		var shot = g.mech.fire(g.mech.position+Vector3.FORWARD*10,.016)[0]
		assert(shot[0].is_equal_approx(g.mech.pistol.global_position))
		var mob = load("res://actors/enemies/destroyer_robot.gd").new()
		mob.configure({"type":"robot","max_hp":10})
		mob.position = g.mech.position + Vector3.FORWARD*5
		mob.mech = g.mech
		g.add_child(mob)
		var bolt = load("res://actors/bullet.gd").new()
		bolt.laser = true
		bolt.setup(shot[0],shot[1],g.mech.bullet_damage)
		g.add_child(bolt)
		for step in 4:
			if not bolt.is_queued_for_deletion(): bolt._process(.01)
		assert(not mob.alive)
		gs.touch_mode = true
	print("OK Y dans les deux vues, sans soin répété")
	g._back_to_title()
	await process_frame
	g._launch("waves",false)
	await process_frame
	g._clear_transients()
	await process_frame
	assert(not g.camera.cockpit and g.mech.visible)
	gs.running = true
	seed(1148)
	v.generate()
	var c = v.buildings[0].position+Vector2i(1,0)
	while v.kind_at(c)!=v.WALL: c.x+=1
	var mid = v.cell_center(c)
	var from = mid-Vector2(0,3)
	var to = mid+Vector2(0,5)
	var enemy = load("res://actors/enemies/zombie.gd").new()
	g.add_child(enemy)
	var knight = load("res://actors/bosses/giant_knight.gd").new()
	knight.configure_boss(1)
	knight.mech = g.mech
	g.mech.position = Vector3(to.x,0,to.y)
	g.add_child(knight)
	assert(v.is_solid_at(mid))
	var bullet = load("res://actors/bullet.gd").new()
	bullet.setup(Vector3(from.x,1,from.y),Vector3.BACK,9000)
	g.add_child(bullet)
	bullet._process(0.1)
	g.mech.aoe_unlocked = true
	g._shockwave()
	for actor in [g.mech,enemy,bullet,knight]:
		v.charge_impact(actor,from,to)
		assert(v.is_solid_at(mid))
	assert(v.move_circle(mid-Vector2(0,2),Vector2(0,1.3),0.45).y<mid.y-1)
	knight.position = Vector3(from.x,0,from.y)
	knight._charge()
	assert(not v.is_solid_at(mid) and v.is_reachable(mid))
	assert(v.move_circle(mid-Vector2(0,2),Vector2(0,1.3),0.45).y>mid.y-1)
	assert(v._visual.get_children().any(func(n): return n.get_script()==load("res://fx/blast.gd")))
	seed(1148)
	v.generate()
	assert(v.is_solid_at(mid) and is_equal_approx(v.height_at_cell(c),3.8))
	var destroyer = load("res://actors/bosses/destroyer_boss.gd").new()
	destroyer.configure_boss(1)
	destroyer.mech = g.mech
	destroyer.cinematic = true
	destroyer.position = Vector3(from.x,0,from.y)
	g.add_child(destroyer)
	destroyer._chase(0.1)
	assert(v.is_solid_at(mid))
	destroyer._lunge = 1.0
	for i in 6:
		destroyer._behaviour(.05)
	assert(not v.is_solid_at(mid))
	print("OK murs, collisions, explosion, restauration, deux charges")
	g._back_to_title()
	await process_frame
	for mode in ["destroyer","destroyer_final"]:
		g._launch(mode,mode=="destroyer_final")
		await process_frame
		var b = g.waves.boss
		assert(b.position==v.start_position() and g.mech.position.distance_to(b.position)==18.0)
		g._intro.advance(6.4,g.camera)
		g._end_intro()
		assert(g.mech.visible != g.camera.cockpit)
		gs.running = true
		while not b.pursuing:
			b.take_damage(99999,b.position)
		assert(b.alive and b.hp==0 and b.is_damage_immune())
		b.take_damage(99999,b.position)
		g._intro.elapsed = 8.49
		g._process(.05)
		var lab = g.lab
		assert(lab and not v.visible and g.camera.environment)
		var d = b.distance_to_mech()
		b._behaviour(0.1)
		assert(b.alive and is_equal_approx(d - b.distance_to_mech(), g.mech.BASE_SPEED * b.PURSUIT_SPEED_RATIO * 0.1))
		var ray = Vector2(lab.ray_position.x, lab.ray_position.z)
		assert(lab.is_reachable(ray))
		assert(lab.crosses_ray(ray - Vector2.RIGHT * 4, ray + Vector2.RIGHT * 4))
		assert(not lab.crosses_ray(ray + Vector2.UP * 4, ray + Vector2.UP * 5))
		var start = g.mech.position
		g._pause()
		g._process(.1)
		assert(g.mech.position == start and g.lab == lab)
		g._resume_or_start()
		var points = progress.points
		if mode == "destroyer":
			# Le rayon renvoie en ville dès la première frame de contact.
			g.mech.position = lab.ray_position
			g._process(.05)
		else:
			gs.autopilot = true
			for i in 1300:
				g._process(.05)
				if not g.lab:
					break
				b._process(.05)
				assert(g.mech.alive)
			gs.autopilot = false
		assert(g.lab == null and v.visible and g.camera.environment == null)
		assert(g.finale!=null and not gs.running)
		var f = g.finale
		assert(f.position.is_equal_approx(v.start_position()))
		assert(g.mech.position.is_equal_approx(v.start_position()))
		f.advance(1.55)
		var tip = f.beam.to_global(Vector3.UP*0.5)
		assert(tip.distance_to(b.anchor_point(b.CORE))<.01)
		f.advance(1.0)
		assert(not b.alive and f.gem.visible and not f.pilot.visible)
		f.advance(6.6)
		assert(f.pilot.get_script()==load("res://actors/pilot.gd"))
		assert(f.pilot.visible and f.hatch.rotation.x>1.8)
		f.advance(2.4)
		assert(f.gem.global_position.distance_to(f.glove.global_position)<.2)
		f.advance(.9)
		assert(not f.gem.visible and not f.pilot.visible and f.flash.color.a>.95)
		f.clock=13.29
		g._process(.05)
		assert(g.state==g.State.TITLE and progress.crystal_unlocked and progress.points==points+20)
		assert(g._body.text==g.VICTORY_LINE and g.finale==null)
		var cfg=ConfigFile.new()
		assert(cfg.load("user://progression.cfg")==OK and cfg.get_value("progression","cristal"))
		assert(load("res://assets/sfx/victoire.wav").get_length()>3.0)
		assert(load("res://assets/sfx/victoire_robot.wav").get_length()>3.0)
		print("OK ",mode," victoire et progression")
		await process_frame
	g._victory()
	assert(progress.robot_unlocked)
	g._launch("robot",false)
	await process_frame
	var mode = g.challenge
	assert(mode.statue and not mode.windows.is_empty())
	for i in 141:
		mode.tick(1.0,get_nodes_in_group("enemies"))
		var bot = get_nodes_in_group("enemies").back()
		assert(bot.position.y > 9)
		bot._process(1.0)
		assert(bot.position.y == 0)
		if i == 0:
			bot.position = g.mech.position + Vector3.RIGHT*9
			bot.reload_time = .51
			g.mech.invuln = 0
			bot._process(.05)
			assert(bot.laser.visible and g.mech.invuln == 0)
			bot._process(.34)
			assert(g.mech.invuln > 0)
			bot.position = g.mech.position + Vector3.RIGHT*2
			g.mech.invuln = 0
			bot._process(.05)
			assert(bot.punch > 0 and g.mech.invuln > 0)
		bot.die()
		await process_frame
		if mode.robots == 99: assert(progress.feats==0)
		if mode.robots == 100:
			assert(progress.feats==2)
			g.mech.position = mode.statue.position
			g._shockwave()
			assert(mode.beam and not g.lab)
			mode.tick(.8,get_nodes_in_group("enemies"))
			assert(progress.feats==6)
	assert(mode.specials >= 10 and progress.feats==14)
	assert(g.state==g.State.PLAYING and mode.spawned > 140)
	var saved = ConfigFile.new()
	assert(saved.load("user://progression.cfg")==OK and saved.get_value("eclipse","feats")==14)
	g._back_to_title()
	print("OK mode Robot et trois succès")
	for player in root.get_node("AudioManager").get_children():
		player.stop()
		player.stream = null
	for i in 5: await process_frame
	print("ECLIPSE OK")
	quit()
