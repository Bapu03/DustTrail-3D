DUST TRAIL 3D — Godot 4 source prototype
========================================
Open project.godot in Godot 4.3 or later, then press F6/F5 (F5 runs main scene).
No internet required after installing Godot. No external assets.
This is a source project, NOT a compiled APK. It has not been tested on a device.
Landscape, 408 m single race. Touch buttons: left/right, gas, brake.
Keyboard: A/D or arrows, W/S. Reset and blur toggle in HUD.
Procedural terrain, generated normal/roughness textures, sky, shadows,
dust, spring-damper visual suspension, shallow visual ruts and radial speed blur.
Car is a simple procedural model, not a photorealistic imported vehicle.
Ruts are visual; wheel ground sampling does not use the ruts. Physics is an
arcade approximation, not a rigid-body vehicle simulator. No HDRI image,
volumetric fog, baked AO or true velocity-buffer motion blur.
Compatibility renderer is selected for older Android devices. FPS is not guaranteed.
Android export: install Godot Android export templates and configure Android SDK/JDK
in Editor Settings, add Android export preset, then export APK. Test on device.
