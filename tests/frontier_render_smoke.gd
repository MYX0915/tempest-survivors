extends SceneTree

const Actor = preload("res://game/actor.gd")
const EnemyVisuals = preload("res://game/enemy_crowd_visuals.gd")
const ImpactParticles = preload("res://game/impact_particles.gd")

var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(480, 270)
	var fixture := Node3D.new()
	root.add_child(fixture)
	var crowd := EnemyVisuals.new()
	var particles := ImpactParticles.new()
	fixture.add_child(crowd)
	fixture.add_child(particles)
	var camera := Camera3D.new()
	var headless := DisplayServer.get_name() == "headless"
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 8.0
	fixture.add_child(camera)
	camera.current = true
	var actors: Array[Actor] = []
	for i in range(40):
		var actor := Actor.new()
		actor.configure(&"skeleton")
		fixture.add_child(actor)
		actors.append(actor)
	for origin in [Vector3(192, 0, -160), Vector3(-256, 0, 224)]:
		await _check_frontier(camera, crowd, particles, actors, origin)
	if not headless:
		await _check_hit_silhouette(camera, crowd, particles, actors)
	fixture.free()
	await process_frame
	for failure in _failures:
		printerr("FAIL: ", failure)
	if _failures.is_empty():
		if headless:
			print("PASS: frontier enemy and particle bounds follow active instances; drawing and silhouettes require windowed verification.")
		else:
			print("PASS: frontier enemy and particle bounds follow active instances; renderer draws both batches away from the origin.")
	quit(0 if _failures.is_empty() else 1)


func _check_frontier(camera: Camera3D, crowd: EnemyVisuals, particles: ImpactParticles, actors: Array[Actor], origin: Vector3) -> void:
	camera.look_at_from_position(origin + Vector3(0, 8, 8), origin)
	for i in range(actors.size()):
		actors[i].position = origin + Vector3(-3.7 + float(i % 8) * 0.47, 0, float(i / 8.0) * 0.50)
	crowd.sync(actors, camera.global_basis, true)
	var mesh: MultiMesh = crowd._bands[actors[0].sprite.texture].view.multimesh
	_check(mesh.visible_instance_count == 40 and mesh.custom_aabb.has_point(actors[0].sprite.global_position), "crowd box contains distant sprite centers")
	var effect_at := origin + Vector3(2.75, 0.85, 0)
	particles.advance(1.0)
	particles.burst(effect_at, Color.MAGENTA, 80)
	particles.advance(0.20)
	var box := particles.multimesh.custom_aabb
	_check(box.has_point(particles._positions[0]), "particle box contains moving frontier sparks")
	_check(not box.has_point(Vector3.ZERO) and not mesh.custom_aabb.has_point(Vector3.ZERO), "batches do not retain stale origin bounds")
	if DisplayServer.get_name() != "headless":
		await _verify_draw(crowd, particles, origin)


func _verify_draw(crowd: EnemyVisuals, particles: ImpactParticles, at: Vector3) -> void:
	crowd.hide()
	particles.hide()
	var empty := await _frame()
	crowd.show()
	var enemies := await _frame()
	crowd.hide()
	particles.show()
	var sparks := await _frame()
	crowd.show()
	_check(_differs(empty, enemies), "renderer draws batched enemies at %s" % at)
	_check(_differs(empty, sparks), "renderer draws active particles at %s" % at)


func _check_hit_silhouette(camera: Camera3D, crowd: EnemyVisuals, particles: ImpactParticles, actors: Array[Actor]) -> void:
	particles.hide()
	for actor in actors:
		actor.hide()
	crowd.hide()
	var background := await _frame()
	crowd.show()
	var target := actors[0]
	var bystander := actors[1]
	var pair: Array[Actor] = [target, bystander]
	var center: Vector3 = camera.global_position - camera.global_basis.z * 9.0
	target.position = center - camera.global_basis.x * 1.0
	bystander.position = center + camera.global_basis.x * 1.0
	target.show()
	bystander.show()
	for dense in [false, true]:
		target.hit_flash_until = 0.0
		crowd.sync(pair, camera.global_basis, dense, 0.0)
		var normal := await _frame()
		target.hit_flash_until = Actor.HIT_FLASH_DURATION
		crowd.sync(pair, camera.global_basis, dense, 0.0)
		var flash := await _frame()
		var split := floori(camera.unproject_position(center).x)
		_check(_white_silhouette(background, normal, flash, split), "hit flash paints only the target silhouette (dense=%s)" % dense)
		crowd.sync(pair, camera.global_basis, dense, Actor.HIT_FLASH_DURATION)
		_check(not _differs(await _frame(), normal), "expiry restores original colors (dense=%s)" % dense)


func _white_silhouette(background: Image, normal: Image, flash: Image, split: int) -> bool:
	var opaque := 0
	for y in range(flash.get_height()):
		for x in range(flash.get_width()):
			var prior := normal.get_pixel(x, y)
			var after := flash.get_pixel(x, y)
			if x >= split or prior == background.get_pixel(x, y):
				if prior != after:
					return false
			elif after.r > 0.99 and after.g > 0.99 and after.b > 0.99:
				opaque += 1
			else:
				return false
	return opaque >= 32


func _frame() -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func _differs(a: Image, b: Image) -> bool:
	return a.get_data() != b.get_data()


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
