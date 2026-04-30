# Catacomb Zero

**Catacomb Zero** is a minimalist survival dungeon crawler built for the PICO-8 fantasy console. The player descends through dark, hostile floors while managing limited torchlight, avoiding unseen threats, and fighting enemies in tight maze-like corridors.

The game emphasizes tension, resource pressure, and atmosphere rather than speed or complexity.

---

## Overview

In *Catacomb Zero*, you explore a series of underground floors where visibility depends on a fading torch. Enemies emerge from the darkness as you search for the exit stairs to descend deeper. Each step matters. Each mistake costs survival time.

Your objective is simple:

**Reach the exit stairs on each floor before your light—or your health—runs out.**

---

## Features

* Grid-based dungeon exploration
* Limited torchlight visibility mechanic
* Multiple enemy types with escalating difficulty
* Three handcrafted dungeon floors
* Persistent health and torch carryover between floors
* Particle effects for combat feedback
* Screen shake and atmospheric scare messages
* Step counter and kill tracker for flavor and progression feel

---

## Controls

| Key        | Action                           |
| ---------- | -------------------------------- |
| Arrow Keys | Move / attack by bumping enemies |
| Z          | Confirm / view instructions      |
| X          | Relight torch                    |

Movement into enemies performs an attack automatically.

---

## Gameplay Mechanics

### Torchlight System

Your torch determines how much of the dungeon you can see. It drains as you spend time. If it runs out, darkness penalties begin to apply and survival becomes significantly harder.

Relight strategically.

### Combat

Combat occurs through movement. Walking into an enemy deals damage. Stronger enemies appear on deeper floors.

Positioning matters more than speed.

### Floor Progression

Reaching the exit staircase advances you to the next floor. When descending:

* Health is preserved
* Torch gains a small recharge bonus
* Enemy difficulty increases

Survival is rewarded.

### Fear System

Ambient scare messages and heartbeat effects increase tension as danger rises. These elements are cosmetic but reinforce the game's survival-horror tone.

---

## Enemy Types

Later floors introduce tougher enemies with:

* Higher health
* Slower but stronger attacks
* Increased presence density

Learning movement patterns improves survival chances.

---

## Technical Details

Developed for **PICO-8 (version 0.2.x compatible)**.

Map layout uses tile-based arrays parsed at runtime. Enemy placement avoids spawning near the player start location. Particle systems handle blood and spark effects during combat events.

Game state tracks:

* Current floor
* Player health
* Torch energy
* Step count
* Enemy kills

These reinforce progression and tension.

## Design Goals

Catacomb Zero focuses on:

* claustrophobic exploration
* readable mechanics
* short-session survival gameplay
* tension through limited visibility
* minimal UI dependency

The experience is intended to feel immediate, dangerous, and replayable.

---

## Credits

Created as a PICO-8 dungeon survival prototype.

All gameplay logic, map layout, particle effects, and progression systems implemented in Lua within a single cartridge file.

---

## License

Add your preferred license here (MIT, CC0, GPL, etc.).
