# MASTER PROMPT — paste everything below the line into the "Hyperrealistic Blender scenes" session

---

You are my 3D art lead. Using Blender MCP (Blender 5.3), build ALL the 3D assets for my TSA VR first-aid simulation. Quality bar: polished, cohesive, "AAA indie" sci-fi — every asset should look finished, not like a blockout. Work through the list in order, and after EACH asset: render a preview, critique it honestly yourself (silhouette, bevels, material variety, scale, does it read clearly from 1 m away in VR?), fix what's weak, THEN export.

## The project (so you understand what you're building)
A VR first-aid simulation set aboard a spaceship. An asteroid breaches the medbay hull, debris hits the ship's engineer, he bleeds heavily from his right thigh, then goes into cardiac arrest. The player stops the bleeding with a tourniquet, then performs CPR. If they succeed, the engineer revives and repairs the reactor console; if not, the ship explodes. A holographic medical AI drone called ARIA coaches the player in Training Mode. Engine: Godot 4.7, Mobile renderer, running on a LOW-END laptop over PC VR — performance matters.

## Art direction
- Style: grounded, "used future" hard sci-fi (think Alien: Isolation meets The Expanse) but clean and readable. Stylized-realistic, not cartoon.
- Palette: gunmetal and graphite structure, off-white medical panels, cyan/teal accent lights (emissive), orange-and-black hazard striping, small red emergency details.
- Hard-surface polish: bevel every visible hard edge (Bevel modifier, 2–3 segments, harden normals / Weighted Normal modifier), panel seams, bolts, greebles where they add detail — never flat untreated boxes.
- Materials: PBR (Principled BSDF only — no procedural nodes that won't export). Bake procedural detail into textures if you use it. Emissive parts in their own materials whose names start with `EMIT_` so I can drive them in Godot.

## Hard performance budget (laptop VR)
- Whole medbay environment: max ~120k triangles. Engineer: max ~20k. Each prop: max ~5k.
- Textures: 1K–2K max, prefer trim sheets / shared materials. Max ~25 materials across everything.
- No subdivision left un-applied, no hidden high-poly leftovers, no lights or cameras in exports.

## Technical rules (VERY important — my code depends on these)
- Real-world scale: 1 Blender unit = 1 meter. Apply all transforms (Ctrl+A → All Transforms) before export.
- Godot coordinate setup: export with +Y Up (glTF default).
- Every object gets a clear name (no "Cube.034"). Use the exact names below when listed.
- Export each asset as **glTF Binary (.glb)**, with materials, Apply Modifiers ON, animations ON where listed, to:
  `C:\Users\jonat\OneDrive\Documents\tsa-vr-simulation-2026-2027\assets\models\`
- Save each source .blend to: `C:\Users\jonat\OneDrive\Documents\tsa-vr-simulation-2026-2027\assets\blender\`
- Save each preview render (PNG) to: `C:\Users\jonat\OneDrive\Documents\tsa-vr-simulation-2026-2027\assets\previews\`
- Create those folders if they don't exist.

## Room layout (match this so it fits my code)
Origin (0,0,0) is the center of the medbay floor. Room is 6 m wide (X from −3 to +3), 8 m deep (Z from −4 to +4), 3 m tall. The player stands near (0, 0, 0.75) facing −Z. The engineer lies on the floor around X −0.8 … +0.9, Z 0. Keep the center ~2.5 × 2.5 m of floor CLEAR.

## ASSET LIST (in this order)

### 1. `medbay.glb` — the environment
- Floor: metal deck plates with grating strips and a few drains; subtle wear.
- Walls: layered panel walls (off-white med panels over a gunmetal frame), cable trays, pipes, vents.
- Ceiling: structural ribs + long light-strip fixtures (emissive material `EMIT_Ceiling`).
- **−Z wall (front)**: a big viewport window opening, about X −1.5…+1.5, Y 1.0…2.3, with a frame and thin glass (separate object `Window_Glass`). Space will be visible through it.
- **+X wall**: the reactor/engineering console `Console_Reactor` at about (2.7, 0, 0) with screens (`EMIT_Screens`), and right next to it the hull section that the asteroid breaks: make TWO versions of that wall section around (3.0, 1.5, −0.9): `Hull_Intact` and `Hull_Breached` (torn, peeled-back metal petals, exposed insulation, glowing hot edges `EMIT_HotMetal`). I'll toggle them in Godot. The hole should be ~1.2 m wide.
- A medical bed, wall cabinets, a defibrillator wall station, a crash cart, an oxygen tank rack, signage decals ("MEDBAY 02", hazard arrows, bay numbers).
- Two red rotating emergency beacon housings on the ceiling (`Beacon_A`, `Beacon_B`), lens material `EMIT_Alarm`.
- One empty (no mesh) named `Breach_Point` at the center of the hull hole, and one named `Console_Point` in front of the console screen.

### 2. `engineer.glb` — the injured crew member (most important asset)
- Adult ship engineer in a worn orange-and-charcoal utility jumpsuit with tool belt, rolled sleeves, ID patch, no helmet. Realistic-stylized proportions, ~1.78 m tall. Clean topology around joints so it deforms well.
- Rig: clean humanoid armature (Rigify-generated deform bones or a Mixamo-compatible skeleton). Weight paint carefully — no candy-wrapper elbows or collapsing hips.
- Animations (separate actions, exact names, pushed to NLA so they export):
  - `Idle_Working` — standing at a console, typing/adjusting (loop)
  - `Hit_Collapse` — struck from his front-right, thrown backward, lands on his back on the floor (about 1.5 s, ends lying flat, head toward −X)
  - `Lying_Hurt` — lying on back, in pain, subtle breathing (loop)
  - `Lying_Unconscious` — lying still, no breathing (loop)
  - `Revive_Gasp` — sudden gasp/cough, chest heave (1 s)
  - `Get_Up` — rolls to side and stands up (2 s, ends standing)
  - `Repair_Console` — working urgently on the console (loop)
- Wound: a torn, blood-soaked area on the front of the RIGHT mid-thigh (separate object `Wound_Thigh` parented to the thigh bone, so I can show/hide it).
- Empties parented to bones (named exactly, used by my CPR and tourniquet code):
  - `CPR_Point` — on the chest surface at the lower half of the sternum (center of chest, between nipples).
  - `Wound_Point` — on the wound surface.
  - `Tourniquet_Zone` — on the right thigh, 2–3 inches (5–8 cm) ABOVE the wound (toward the hip).
- Default pose in the file: standing, facing +X.

### 3. `tourniquet.glb` — CAT-style combat tourniquet
- Black nylon strap with Velcro texture, red-tipped windlass rod, windlass clip, time-label strip (white tag).
- Two objects/states: `Tourniquet_Rolled` (folded/rolled as it would be in a kit) and `Tourniquet_Applied` (a loop sized to wrap a thigh, ~11 cm inner diameter, windlass on top).
- Shape key or animation `Tighten` that twists the windlass 3 turns if possible.

### 4. `trauma_kit.glb` — orange hard-shell trauma kit
- About 50 × 35 × 15 cm, orange with a black rubber trim and a white cross/"TRAUMA" label, latches.
- Lid as a separate object `Kit_Lid` with its pivot on the hinge; animation `Open` (0.6 s).
- Inside: foam cutouts, gauze rolls, gloves, shears (low detail, they're background).

### 5. `aria_drone.glb` — ARIA, the holographic medical AI
- Floating spherical drone ~25 cm: sleek white shell with a glowing cyan "eye" ring (`EMIT_AriaEye`) and an orbiting halo ring as a separate object `Aria_Ring`, plus 3 tiny stabilizer fins.
- Animations: `Hover_Idle` (gentle bob + ring spin, loop), `Talk` (eye pulse, loop), `Glitch_Shutdown` (jitter, ring drops, 1 s).

### 6. `debris.glb` — impact debris set
- 6 asteroid rock chunks (`Rock_01`…`Rock_06`, 8–30 cm, rough, with glowing hot cracks `EMIT_HotRock`).
- 6 twisted hull metal shards (`Shard_01`…`Shard_06`, 10–40 cm, bent, with scorched edges).
- Each piece with its origin at its center of mass.

### 7. `dashboard_frame.glb` — holographic results screen frame
- A floating sci-fi frame ~1.6 × 1.0 m, thin and elegant, with corner brackets and emitter bars (`EMIT_Holo`). The center stays EMPTY (I render the data there in Godot).

## When everything is done
Give me a short list of every exported file and any names that differ from the ones above. If you couldn't make the character animations look good, say so honestly — keep the rig clean and Mixamo-compatible so I can fix animations another way.
