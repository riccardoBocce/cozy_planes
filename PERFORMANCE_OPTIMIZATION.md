# Piano di Ottimizzazione Prestazioni — Cozy Planes

Questo documento elenca i colli di bottiglia CPU/GPU/caricamento individuati nel progetto e le modifiche da applicare in ordine di priorità per migliorare fluidità e FPS.

---

## Priorità 1 — Impatto Alto (Quick Wins con massimo guadagno FPS)

### 1. Ottimizzare la Sintesi Audio dell'Elica (CPU)
* **File coinvolto**: `propeller_audio.gd` (righe 3, 23–29, 37–97).
* **Problema**: il loop `for i in range(frames)` genera 44.100 campioni/sec in GDScript puro sul main thread (~735–1500 iterazioni/frame con `sin`, `exp`, `tanh`, `fmod`, `randf_range`, `push_frame`), consumando diversi millisecondi di CPU per frame e peggiorando quando calano gli FPS.
* **Azioni**:
  1. **Opzione rapida**: ridurre `sample_rate` da `44100.0` a `16000.0`–`22050.0` Hz (per un rombo da 20–80 Hz la qualità percepita è pressoché identica con 1/3 del carico CPU) e ridurre le chiamate trigonometriche per campione (es. usare `push_buffer(PackedVector2Array)` anziché `push_frame` singolo).
  2. **Opzione ottimale (costo ~0 ms/frame)**: pre-generare in `_ready()` un breve campione ciclico in un `AudioStreamWAV` (loopato) e modularne in `_process` solo `pitch_scale` e `volume_db` in base a manetta e velocità.
* **Verifica**: monitorare il tempo CPU di `_process` nel Profiler di Godot (riduzione attesa: 3–8 ms/frame).

---

### 2. Alleggerire Terrain3D e Shader Oceano (GPU)
* **File coinvolti**: `proj1.tscn` (righe 57, 70–77, 164–178), `addons/terrain_3d/extras/shaders/M_ocean.tres` (righe 23–45), `project.godot` (riga 15).
* **Problema**:
  * `M_ocean.tres` ha attivi `refraction_strength = 0.02` (forza copia full-screen di `SCREEN_TEXTURE` e `DEPTH_TEXTURE` in Forward+), `light_scattering_enabled = true`, `foam_enabled = true` fino a `3072 m` e `foam_shore_enabled = true`.
  * `show_grid = true` e `show_region_grid = true` sono attivi in runtime sullo shader del terreno.
  * `Terrain3DMeshAsset` (erba/vegetazione) ha `density = 10.0`, `lod0_range = 128.0`, trasparenza con `backlight_enabled` e ombre (`last_shadow_lod = 0`).
  * `project.godot` usa il renderer `Forward Plus` in fullscreen nativo (`window/size/mode = 3`).
* **Azioni**:
  1. Disattivare `show_grid = false` e `show_region_grid = false` su `Terrain3D` in `proj1.tscn`.
  2. Creare una copia locale di `M_ocean.tres` (per non modificare l'addon) e alleggerirla:
     * `refraction_strength = 0.0` (evita il grab full-screen)
     * `light_scattering_enabled = false`
     * ridurre `foam_distance` (es. `400.0`–`600.0`) e `ocean_mesh_lods` da `6` a `4` (con `ocean_vertex_spacing = 4.0`).
  3. Se la vegetazione dipinta sul terreno è pesante, ridurre `density` / `lod0_range` e disattivare le ombre (`last_shadow_lod = -1` o `cast_shadow = OFF`) sul `Terrain3DMeshAsset`.
  4. Valutare il passaggio del renderer da `Forward Plus` a **`Mobile`** in `project.godot` (molto più veloce su GPU integrate/medie e ideale per uno stile *cozy*).
* **Verifica**: misurare il frame time GPU nel Monitor di Godot prima e dopo lo switch di oceano/renderer.

---

### 3. Culling dei Raycast in Volo e Riduzione Costo Collisioni Terrain3D (CPU/Fisica)
* **File coinvolti**: `plane.gd` (righe 565–599, 670–690), `proj1.tscn` (righe 169–170).
* **Problema**:
  * In `plane.gd`, ogni tick fisico (60 Hz) vengono eseguiti **10 raycast 3D** (1 centro + 2 effetto suolo ali + 3 ruote + 4 `body_points`) anche quando l'aereo vola alto lontano dal suolo.
  * `Terrain3D` con `collision_target = ../plane` e `collision_radius = 32` ricostruisce continuamente i collider Jolt mentre l'aereo vola.
* **Azioni**:
  1. In `plane.gd`, eseguire il raycast centrale `ground_y_center` per primo:
     * Saltare i 2 raycast di effetto suolo (`w_L_glob`, `w_R_glob`) quando `agl > stats.wing_span * 1.2` (impostando `ge_lift = 1.0`, `ge_drag = 1.0`).
     * Saltare i 3 raycast delle ruote e i 4 dei `body_points` quando `agl > 12.0` m (in volo si passa da 10 raycast a **1 solo raycast** per frame, e si può anche ridurre `PHYSICS_SUBSTEPS` da `4` a `1` quando `agl > 12.0` m perché non ci sono sospensioni attive!).
  2. Ridurre `collision_radius` di `Terrain3D` da `32` a `16` (o usare l'API `terrain.data.get_height(pos)` / `get_normal(pos)` al posto dei raycast fisici quando non si è sopra una pista CSG).
* **Verifica**: verificare nel Profiler il calo del tempo di `_physics_process` in volo ad alta quota.

---

## Priorità 2 — Impatto Medio (Draw Calls e UI)

### 4. Sostituire i Nodi CSG con `MeshInstance3D`
* **File coinvolti**: `plane.gd` (righe 85–103), `refuel_zone.tscn` (righe 46–111), `proj1.tscn` (righe 142–190).
* **Problema**: l'aereo crea ~40 nodi `CSGBox3D`/`CSGCylinder3D` separati (ognuno con overhead CSG e draw call dedicata); anche la stazione di rifornimento e le piste usano nodi CSG.
* **Azioni**:
  1. In `plane.gd`, sostituire `CSGBox3D` e `CSGCylinder3D` in `_add_box` e `_add_cyl` con `MeshInstance3D` usando `BoxMesh` e `CylinderMesh` (con `top_radius = 0.0` per i coni).
  2. Convertire i nodi CSG statici di `refuel_zone.tscn` e delle piste in `proj1.tscn` in `MeshInstance3D` + `StaticBody3D`/`CollisionShape3D`.
* **Verifica**: controllare il calo di Draw Calls e CPU render time nel Visual Profiler.

---

### 5. Limitare il Ridisegno degli Strumenti HUD a 20–30 Hz
* **File coinvolti**: `flight_instruments.gd` (righe 18–32, 99–153).
* **Problema**: `update_data()` chiama `queue_redraw()` 60 volte al secondo, eseguendo ogni volta 40 `draw_line()` in loop per riempire il cerchio dell'orizzonte artificiale più archi e stringhe.
* **Azioni**:
  1. Aggiungere un accumulatore di tempo in `flight_instruments.gd` per chiamare `queue_redraw()` al massimo a **25–30 Hz** (ogni `0.033`–`0.04` s).
  2. Sostituire il loop di 40 `draw_line()` in `_draw_attitude_indicator()` con 2 poligoni o `draw_circle` + clipping (`clip_children`) per ridurre drasticamente le chiamate 2D.
* **Verifica**: controllare che gli strumenti restino fluidi alla vista dimezzando il costo CanvasItem 2D.

---

## Priorità 3 — Tempi di Caricamento e Pulizia Scena

### 6. Esternalizzare le Texture Inline di `proj1.tscn` (19,7 MB)
* **File coinvolto**: `proj1.tscn` (righe 79–125).
* **Problema**: 3 `Image` 1024×1024 (`Image_5tkdy`, `Image_dik6l`, `Image_wlu23`) sono salvate inline come `PackedByteArray` testuali dentro `proj1.tscn`, portando la scena a **19,7 MB** e rallentando apertura, caricamento e salvataggio.
* **Azioni**:
  1. Salvare le 3 texture come risorse esterne `.res` o `.png` (o referenziare direttamente le texture già presenti in `res://demo/assets/textures/`).
  2. Risalvare `proj1.tscn` e verificare che il peso scenda da ~20 MB a pochi KB.
