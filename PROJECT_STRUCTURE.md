# Struttura del Progetto — Cozy Planes

Documentazione sintetica dell'organizzazione dei file, dell'architettura e delle convenzioni per aggiungere nuovi aerei e mappe.

---

## Albero dei File

```text
cozy-planes/
├── project.godot                     # Configurazione Godot 4.7, InputMap e main_scene (res://main.tscn)
├── main.tscn / main.gd               # Scena principale: carica mappa + aereo, collega Terrain3D e HUD
├── PROJECT_STRUCTURE.md              # Questa documentazione
├── PERFORMANCE_OPTIMIZATION.md       # Note e priorità per l'ottimizzazione prestazioni
│
├── aircraft/                         # Sistema aerei (fisica, dati, grafica)
│   ├── plane.tscn                    # Scena riutilizzabile dell'aereo (CharacterBody3D + SpringArm3D + Camera3D)
│   ├── plane.gd                      # Fisica 6-DOF, carrello, carburante, telecamera, segnale telemetry_updated
│   ├── plane_data.gd                 # Risorsa PlaneData (parametri aerodinamici, carrello, modello, audio)
│   ├── procedural_piper_visuals.gd   # Costruttore 3D procedurale stile Piper (usato come fallback)
│   └── data/
│       └── default_plane.tres        # Profilo Piper Cozy
│
├── maps/                             # Scenari / mappe di volo
│   ├── map_data.gd                   # Risorsa MapData (nome, descrizione, scena mappa, anteprima)
│   └── island/
│       ├── island.tscn               # Scena mappa Isola (Terrain3D, piste, RefuelStation, SpawnPoint)
│       ├── island_data.tres          # Risorsa MapData che punta a island.tscn
│       └── terrain_data/             # Dati binari Terrain3D dedicati a questa mappa
│
├── ui/                               # Interfaccia utente e strumentazione di volo
│   ├── flight_hud.tscn / .gd         # CanvasLayer indipendente (FlightHUD), ascolta plane.telemetry_updated
│   └── flight_instruments.gd         # Strumenti analogici 2D (velocità, assetto, altitudine, carburante, motore)
│
├── audio/                            # Sintesi e gestione audio
│   └── propeller_audio.gd            # Sintetizzatore procedurale motore 4 cilindri boxer + elica
│
├── props/                            # Oggetti di scena riutilizzabili nelle mappe
│   ├── refuel_zone.tscn / .gd        # Stazione di rifornimento carburante (Area3D)
│   └── models/                       # Modelli Blender (.blend) per alberi e props ambientali
│
├── shaders/                          # Shader e materiali personalizzati
│   ├── cozy_ocean.gdshader           # Shader oceano
│   └── M_cozy_ocean.tres             # Materiale oceano associato
│
├── assets/
│   └── textures/                     # Texture del progetto (es. ground037_alb_ht.png per Terrain3D)
│
├── addons/terrain_3d/                # Plugin Terrain3D
└── demo/                             # Demo originale di Terrain3D (non referenziata, eliminabile se non serve)
```

---

## Flusso di Avvio

1. Godot avvia `main.tscn` (`main.gd`).
2. `Main._ready()` chiama `load_session(default_map, default_plane)` (modificabili direttamente nell'Inspector di `Main`).
3. `load_session()` esegue in ordine:
   * Istanzia `map_data.map_scene`.
   * Cerca il nodo `SpawnPoint` (`Marker3D`) nella mappa.
   * Istanzia `aircraft/plane.tscn` sullo `SpawnPoint` assegnandogli `plane_data`.
   * Collega automaticamente `collision_target = plane` su ogni nodo `Terrain3D` presente nella mappa.
   * Collega `FlightHUD` al segnale `telemetry_updated` dell'aereo attivo.

---

## Come Aggiungere un Nuovo Aereo

1. Duplica un file `.tres` in `aircraft/data/` (es. `default_plane.tres` → `biplano.tres`) e regola i parametri di `PlaneData`.
2. *(Opzionale)* Se l'aereo è un **aliante puro** senza motore, imposta `has_engine = false` in `PlaneData`.
3. *(Opzionale)* Per usare un **modello 3D personalizzato** (Blender/GLTF o scena Godot), assegnalo al campo `visual_scene` di `PlaneData`.
   * Per avere animazioni automatiche senza scrivere codice, nomina i nodi pivot nella scena con questi nomi standard:
     * Superfici / elica: `PropellerPivot`, `LeftAileron`, `RightAileron`, `LeftFlap`, `RightFlap`, `Elevator`, `Rudder`
     * Carrello: `Wheel0` (sx), `Wheel1` (dx), `Wheel2` (ausiliaria), `WheelSpin0..2`, `WheelSmoke0..2`
     * Effetti: `WingtipTrail0`, `WingtipTrail1`
     * Collisioni strutturali: un nodo `ContactPoints` contenente `Marker3D` (in alternativa imposta `body_contact_points` in `PlaneData`).
4. *(Opzionale)* Per un **audio motore diverso**, assegna una scena a `engine_audio_scene` con un metodo `set_engine_state(throttle: float, forward_speed: float)`.

---

## Come Aggiungere una Nuova Mappa

1. Crea una nuova cartella in `maps/` (es. `maps/alps/`) con dentro:
   * La scena della mappa (`alps.tscn`, nodo radice `Node3D`).
   * Un nodo `Marker3D` chiamato **`SpawnPoint`** posizionato e orientato in testata pista (asse `+Z` = direzione di decollo).
   * Eventuale `Terrain3D` con `data_directory = "res://maps/alps/terrain_data"` (non serve impostare `collision_target`).
2. Crea una risorsa `MapData` (`alps_data.tres`) e collegala ad `alps.tscn`.
3. Seleziona `alps_data.tres` in `Main.default_map` (o passala a `main.load_session(alps_data, plane_data)`).

---

## Azioni `InputMap` (`project.godot`)

| Azione | Tastiera | Gamepad |
| :--- | :--- | :--- |
| `throttle_up` / `throttle_down` | `Shift`, `Spazio` / `Ctrl` | `R1`, `A` / `L1`, `B` |
| `brake` | `B` *(o `throttle_down` a 0%)* | `throttle_down` a 0% |
| `flaps_extend` / `flaps_retract` | `F` / `V` | `D-Pad Giù` / `D-Pad Su` |
| `toggle_gear` | `G` | `X` / `Quadrato` |
| `pitch_up` / `pitch_down` | `S`, `Giù` / `W`, `Su` | Stick Sx Y (indietro / avanti) |
| `roll_left` / `roll_right` | `A`, `Sx` / `D`, `Dx` | Stick Sx X |
| `rudder_left` / `rudder_right` | `Q` / `E` | `L2` / `R2` |
| `camera_look_*` | — | Stick Dx |
