# Imported textures keep the original texels: Godot's import option "process/fix_alpha_border" overwrites the colour of every pixel with alpha < 20 by a solid neighbour's
# (palettes: entries of alpha 17 took the green key colour of entry 0, so smoke, sparks and explosions had green edges). Off by [importer_defaults] and tools/fix_imports.mjs.
extends SceneTree

const FILES := ["fx/common/com00/palette.png", "fx/common/com01/palette.png", "fx/common/exp00/palette.png", "fx/weapon/ar/arsw00/palette.png", "enemies/honeb/palette.png",
	"fx/es10/es10_03.png", "fx/dracula/sp05_06.png", "gimmicks/hammer/hummer00.png", "stage00_04/stage00_04_fg.png"]
var th := TestHarness.new(self)

func _init() -> void:
	var d: Dictionary = ProjectSettings.get_setting("importer_defaults/texture", {})
	th.check_eq("new imports leave the alpha border alone", d.get("process/fix_alpha_border", true), false)
	for f: String in FILES:
		var p := "res://assets/" + f
		var raw := Image.new()
		if not FileAccess.file_exists(p) or raw.load(ProjectSettings.globalize_path(p)) != OK:
			th.check(f + " exists", false)
			continue
		var im := (load(p) as Texture2D).get_image()
		raw.convert(Image.FORMAT_RGBA8)
		im.convert(Image.FORMAT_RGBA8)
		var a := raw.get_data()
		var b := im.get_data()
		var wrong := 0
		for k in range(3, a.size(), 4):
			if a[k] > 0 and (a[k] != b[k] or a[k - 1] != b[k - 1] or a[k - 2] != b[k - 2] or a[k - 3] != b[k - 3]):
				wrong += 1
		th.check_eq(f + ": visible texels as in the PNG", wrong, 0)
	th.finish()
