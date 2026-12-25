# Roadmap di Sviluppo — Cozy Planes

Elenco strutturato dei prossimi passi per portare *Cozy Planes* da prototipo di volo a gioco completo.

---

## 0. Igiene Tecnica e Setup Iniziale
- [ ] Inizializzare Git in `cozy-planes/` e fare il push su `https://github.com/riccardoBocce/cozy_planes.git`.
- [ ] Valutare la rimozione di `demo/` (25 MB, demo originale di Terrain3D non referenziata).
- [ ] Aggiornare `PROJECT_STRUCTURE.md` includendo `f15.tres`, `procedural_f15_visuals.gd`, `thrust_models.gd` e `jet_audio.gd`.

---

## Fase 1 — Esperienza Giocabile di Base (UX & Flusso)
Obiettivo: rendere il gioco fruibile dall'avvio al reset senza passare dall'Inspector di Godot.

- [x] **Menu Principale / Hangar rapido**
  - Selezione velivolo (`default_plane.tres`, `f15.tres`, futuri `.tres` in `aircraft/data/`).
  - Selezione mappa (`island_data.tres`, future mappe in `maps/`).
  - Avvio sessione tramite `Main.load_session(map_data, plane_data)`.
- [x] **Menu Pausa, Respawn Rapido e Legenda Comandi**
  - Tasto `Esc` / `Start` per pausa (riprendi, ricomincia in testata pista, cambio aereo/mappa, esci).
  - Tasto rapido `R` / `Select` (tenuto premuto 0.65 s per evitare pressioni accidentali) per riposizionare l'aereo sullo `SpawnPoint`.
  - Legenda grafica dei comandi tastiera/gamepad integrata nel menu pausa.
- [ ] **Completamento HUD (`ui/flight_hud.gd`, `ui/flight_instruments.gd`)**
  - Esporre in `plane.gd` e mostrare sull'HUD gli avvisi già calcolati (`impact_warning_text`: atterraggio duro, finecorsa sospensioni, urti strutturali).
  - Aggiungere **bussola / heading** in alto sullo schermo.
  - Aggiungere indicatori direzionali opzionali verso piste e `RefuelStation`.
- [ ] **Modalità Telecamera Multiple (`C`)**
  - Chase camera (attuale), visuale cockpit/prima persona, visuale libera/cinematica.

---

## Fase 2 — Core Gameplay Loop ("Cozy Flight")
Obiettivo: dare uno scopo rilassante e gratificante al volo.

- [ ] **Sistema Missioni / Attività Cozy** *(scegliere 1 o più moduli)*
  - **Consegne / Posta aerea**: ritiro pacco su una pista, volo verso pista/isola di destinazione, bonus per atterraggio morbido (*butter landing* usando `last_touchdown_vy`).
  - **Esplorazione & POI**: punti di interesse sull'isola (fari, baie, picchi) da sorvolare o fotografare.
  - **Percorsi / Anelli panoramici**: circuiti aerei rilassati per prendere confidenza con i diversi velivoli.
- [ ] **Sistema Danni Leggeri / Riparazione**
  - Collegare atterraggi violenti / urti strutturali a uno stato di integrità leggero, ripristinabile alla `RefuelStation` o con respawn.
- [ ] **Logbook / Statistiche Pilota (salvataggio locale)**
  - Ore di volo, atterraggi riusciti, miglior rateo di discesa al touchdown, consegne completate.

---

## Fase 3 — Atmosfera, Mondo & Game Feel
Obiettivo: rendere il volo vivo, immersivo e fedele allo stile *cozy*.

- [ ] **Audio & Sintesi Procedurale**
  - [x] Portare `audio/propeller_audio.gd` su architettura `AudioStreamWAV` pre-bakata (come `audio/jet_audio.gd`, costo ~0 ms/frame).
  - [x] Aggiungere effetti audio ambientali e di volo: vento/aria + fischio aerodinamico in manovra/sideslip, cigolio sospensioni e thump al touchdown (`audio/flight_foley_audio.gd`).
  - [ ] Completare audio opzionali residui: avviso acustico di stallo, suono pompa rifornimento, audio flap/carrello e ritocco `jet_audio.gd`.
  - [ ] Definire un sistema audio modulare per nuovi motori (es. turboelica, aliante/vento puro).
- [ ] **Vento e Termiche**
  - Vento ambientale globale/locale (intensità e direzione).
  - Colonne termiche ascensionali e dinamica di pendio (abilita il volo in aliante puro).
- [ ] **Arricchimento della Mappa (`maps/island/island.tscn`)**
  - Esportare in `.glb` (o abilitare import) i modelli in `props/models/` e popolare l'isola con alberi/boschi.
  - Aggiungere props aeroportuali: hangar, segnaletica pista, **manica a vento** animata in base al vento, moli/fari.
  - Aggiungere nuvole stilizzate o volumetriche leggere.
- [ ] **Orari del Giorno e Meteo**
  - Preset selezionabili (Mattino, Mezzogiorno, Tramonto dorato, Notte con luci pista e luci di navigazione sull'aereo).

---

## Fase 4 — Ottimizzazioni & Nuovi Contenuti
Obiettivo: consolidare prestazioni e ampliare varietà di velivoli e scenari.

- [ ] **Applicare i fix residui di `PERFORMANCE_OPTIMIZATION.md`**
  - Collegare `shaders/M_cozy_ocean.tres` in `island.tscn` al posto di `M_ocean.tres` dell'addon e disattivare `show_grid` / `show_region_grid`.
  - Esternalizzare le 3 `Image` inline da `island.tscn` (riduzione da ~19 MB a pochi KB).
  - Culling dei raycast e riduzione `PHYSICS_SUBSTEPS` in `plane.gd` quando `agl > 12.0` m.
  - Convertire `procedural_piper_visuals.gd` e le piste da CSG a `MeshInstance3D`.
  - Limitare il ridisegno di `flight_instruments.gd` a 25–30 Hz e ottimizzare il disegno dell'orizzonte artificiale.
- [ ] **Nuovi Velivoli (`aircraft/data/`)**
  - Aliante puro (`has_engine = false`, `thrust_model = NONE`) per volare sulle termiche.
  - Idrovolante / anfibio per ammarare sull'oceano.
- [ ] **Nuove Mappe (`maps/`)**
  - Seconda mappa tematica (es. vallata alpina o arcipelago di fiordi) sfruttando la struttura `MapData`.
