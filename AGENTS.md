# Cozy Planes — Architettura Multi-Agente e Regole Condivise

Questo progetto utilizza un team di agenti specializzati persistenti definiti in `.agents/agents/`, orchestrati dalla **chat principale**.

## Regola d'Oro del Progetto
- **Realismo ovunque**: fisica 6-DOF, aerodinamica, propulsione, carrello, dimensioni e proporzioni dei velivoli (`1 unità Godot = 1 metro`), scale delle piste, orografia e props devono essere realistici.
- **Solo l'estetica può essere cozy**: lo stile *cozy* riguarda esclusivamente la direzione artistica (palette calda, illuminazione morbida, materiali stilizzati/tattili, atmosfera accogliente), mai proporzioni cartoon o fisica arcade.
- Il codice disaccoppia fisica e geometria tramite i pivot standard (`PROJECT_STRUCTURE.md`), ma misure fisiche (`PlaneData`) e modelli 3D devono sempre coincidere.

## Ruoli e Ownership dei File

| Agente | File | Responsabilità | Ownership |
| :--- | :--- | :--- | :--- |
| **Chat Principale (Orchestratore & Gameplay)** | *(sessione principale)* | Orchestrazione agenti, gameplay loop (missioni, consegne, logbook), contratti tra domini, `ui/`, `audio/`, integrazione finale | `main.gd`, `main.tscn`, `ui/`, `audio/`, `project.godot`, docs |
| **`cozy-graphics`** | `.agents/agents/cozy-graphics.md` | Estetica cozy, modelli 3D realistici, props riutilizzabili, materiali e shader | `props/`, `shaders/`, `assets/`, `aircraft/*_visuals.*` |
| **`flight-physics`** | `.agents/agents/flight-physics.md` | Fisica 6-DOF realistica, aerodinamica, propulsione, carrello, atmosfera | `aircraft/plane.gd`, `aircraft/plane_data.gd`, `aircraft/thrust_models.gd`, `aircraft/data/*.tres` |
| **`world-map`** | `.agents/agents/world-map.md` | Level design, `Terrain3D`, piste realistiche, piazzamento props, performance mappa | `maps/` |

## Linee Guida per l'Orchestrazione
1. **Evita conflitti sui file `.tscn`**: non delegare mai a due agenti modifiche contemporanee sullo stesso file `.tscn` o `.gd`.
2. **Definisci i contratti prima di delegare**: quando si aggiunge un nuovo aereo o una nuova meccanica (es. vento, manica a vento, nuovo velivolo), l'orchestratore specifica prima misure reali, nomi dei nodi/segnali e parametri condivisi.
3. **Verifica integrata**: dopo il lavoro degli agenti specialisti, l'orchestratore verifica la coerenza tra fisica, grafica, mappa e gameplay.
