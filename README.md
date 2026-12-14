# CLC Mage (v1.0.1)

Predictive spell-weaving priority queue, 12-slot per-spec tracker, and raid utility HUD for **World of Warcraft: Wrath of the Lich King (3.3.5a)** Mages.

Built specifically for legacy **3.3.5a** (`Interface: 30300`), **CLC Mage** supports all four WotLK Mage specs—**Arcane**, **Fire (TTW)**, **Frostfire (FFB)**, and **Frost**—while keeping situational cooldowns and utility spells strictly in the tracker grids so you stay in full control of encounter timing.

![CLC_MAGE Panel](https://i.imgur.com/VOtGrvW.png)

---

## Features

### Automatic 4-Spec Detection (Dual Spec Ready)
* Automatically detects **Arcane**, **Fire (TTW)**, **Frostfire Bolt (FFB)**, and **Frost** via active Dual Spec talents (distinguishing TTW Fire from Frostfire by checking **Icy Veins** vs. **Torment the Weak**).
* Automatically switches priority engines, HUD phase badges, and 12-slot tracker profiles when you swap specs.
* Remains completely dormant on non-Mage characters.

### 3-Slot Predictive Spell-Weaving Queue
* Displays your current cast (`NOW`) alongside two predictive lookahead slots (`2` and `3`), projecting active casts, channels (**Arcane Missiles** / **Evocation**), PoM-safe haste-scaled GCDs, and in-flight spell sync windows.
* **Low-Overhead Raid Engine:** Reacts immediately to both player and target aura changes (with a `0.03s` micro-throttle on target debuff bursts) and uses pooled aura, simulation, and queue tables to avoid per-tick garbage collection churn in 25-man raids.
* **No Cooldown Clutter in the Queue:** Situational cooldowns (**Mirror Image**, **Combustion**, **Icy Veins**, **Arcane Power**, **Evocation**, **Mana Sapphire**, **Engineering Gloves**) and utility spells are tracked in the 12-slot grid rather than forced into the rotation queue.
* **Arcane:** Tracks **Arcane Blast** debuff stacks (`0–4`, 8s WotLK 3.3.5a duration with dynamic server duration sync) and `+175%` mana scaling across Burn (during **Arcane Power** / **Icy Veins** or final boss TTD) and Conserve phases, weaves **Missile Barrage** procs, and protects active **Arcane Missiles** and **Evocation** channels from clip flashing.
* **Fire (TTW) & Frostfire (FFB):** Prioritizes instant **Hot Streak** **Pyroblast**, **Living Bomb** (cast whenever talented and target TTD is unknown or `>= 12s`; never clipped early), and **Fireball** / **Frostfire Bolt** filler.
* **Optional Scorch Mode (OFF by default):** Keeps **Scorch** out of the priority queue unless explicitly enabled via Config or `/clcmage scorch`. Includes a **Respect Warlock Shadow Mastery** toggle so you only refresh `+5%` spell crit on bosses and encounter adds when needed.
* **Frost:** Prioritizes **Deep Freeze** on **Fingers of Frost**, rescues expiring **Brain Freeze** procs, weaves **Fingers of Frost** Shatter combos right behind in-progress **Frostbolt** casts (**Frostbolt** -> instant **Brain Freeze** **FFB** or **Ice Lance**), and suggests **Summon Water Elemental** only when missing and off cooldown.
* **Smart AoE Mode:** Casting **Blizzard** or **Flamestrike** (plus **Arcane Explosion** automatically in Arcane, with an optional toggle for all specs) suspends single-target spam with a 4.5s grace window. Casting any single-target spell immediately exits AoE Mode.

### 12-Slot Configurable Tracker Grid (Left 1–6 | Right 7–12)
Every spec has its own 12-slot layout configurable through categorized dropdowns:
* **Target Debuffs & Stacks:** Living Bomb, Ignite *(CLEU fallback past the 25-man 40-debuff cap)*, Improved Scorch *(unified raid `+5%` Spell Crit tracker covering Improved Scorch, Winter's Chill, and Warlock Shadow Mastery)*, Winter's Chill, Slow, Arcane Blast Stacks.
* **Self Buffs & Procs:** Hot Streak, Heating Up *(virtual 1-crit pre-proc CLEU tracker)*, Missile Barrage, Clearcasting, Fingers of Frost, Brain Freeze, Active Armor *(Molten / Mage / Ice / Frost Armor)*, Focus Magic, Water Elemental Status.
* **Cooldowns & Items:** Arcane Power, Presence of Mind, Icy Veins, Combustion *(active stacks + CD)*, Mirror Image *(30s uptime + CD)*, Evocation, Deep Freeze, Cold Snap, **Mana Sapphire** *(displays remaining charges + 2-minute CD + ready glow)*, **Engineering Gloves** *(auto-verifies Engineering `>= 400` and Hyperspeed Accelerators on Slot 10)*, Combat Potion *(Speed / Wild Magic with bag count and combat lockout)*, Trinket 1, Trinket 2, Racial Cooldown *(Berserking / Arcane Torrent)*.
* **Utility & Defensives:** Ice Block *(tracks active immunity, CD, and **Hypothermia** lockout after Cold Snap)*, Invisibility, Blink, Counterspell, Frost Nova, Cone of Cold, Fire Ward, Frost Ward, Ice Barrier, Dragon's Breath, Blast Wave, Fire Blast, Arcane Barrage.

### Raid HUD & Encounter Intelligence
* **Auto-Hiding Target Cast Bar & Target-of-Target Pill:** Appears above the HUD whenever your target casts or channels, showing interrupt status and the boss's current target (flashing red **`>> YOU <<`** for instant mechanic/Spell awareness).
* **Mana Bar & Phase Badge:** Displays current mana with a configurable floor/conserve tick mark alongside a live spec badge (`BURN xN` / `CONS xN` / `AB xN`, `FURY XX%` at `<= 35%` HP, `FoF xN` / `BF`, `AOE XX%`, and `*` when Scorch Mode is active).
* **Time-To-Die (TTD) Engine:** Built-in 3.3.5a raid boss and encounter-add database (ICC, RS, ToC, Ulduar, Naxx, VoA, OS, EoE, Onyxia) with Heroism/Bloodlust DPS normalization and the Lich King 10% phase-end floor. Only appears once the estimate is certain and automatically gates **Living Bomb** and Arcane final-burn timing.
* **Alert Banner:** Docks under the Mana Bar to warn when **Molten / Mage / Ice Armor** is missing (all specs) or when a Frost Mage's **Water Elemental** is missing and off cooldown.

---

## Download & Installation

### Option 1: Download from Releases (Recommended)
1. Click **Releases** on the right-hand side of this repository and open the latest release (e.g., `v1.0.1`).
2. Under **Assets**, download the release `.zip` file.
3. Open the downloaded `.zip` file and extract/move the **`CLC_MAGE`** folder inside directly into your World of Warcraft `AddOns` directory:
   ```text
   World of Warcraft\Interface\AddOns\CLC_MAGE\
   ```

### Option 2: Download via the Green `<> Code` Button
1. Click the green **`<> Code`** button at the top of this repository and select **Download ZIP**.
2. Open the downloaded `.zip` file and locate the **`CLC_MAGE`** folder inside the archive.
3. **Do not rename the folder**—just move/extract the `CLC_MAGE` folder inside the zip directly into your World of Warcraft `AddOns` directory:
   ```text
   World of Warcraft\Interface\AddOns\CLC_MAGE\
   ```

### Verify Installation
1. Confirm that `CLC_MAGE.toc` sits directly inside your `CLC_MAGE` folder:
   ```text
   World of Warcraft\Interface\AddOns\CLC_MAGE\CLC_MAGE.toc
   ```
2. Launch WoW (or run `/reload` if you were already in-game), open **AddOns** on the character select screen, and make sure **CLC Mage** is enabled.

---

## Using CLC Mage in a Raid

### 1. Pre-Pull Setup
* **Position & Lock:** Unlock the HUD with `/clcmage unlock` (or **Right-Click** the Frostfire minimap button), drag it into position near your character/cast bar, then lock it with `/clcmage lock` (or **Right-Click** the minimap button again) so it becomes click-through.
* **Preview Your Layout:** Run `/clcmage test` to populate all 3 priority slots, 12 tracker slots, the Target Cast Bar, TTD badge, and Alert Banner for your active spec while adjusting scale and placement.
* **Configure Trackers:** **Left-Click** the minimap button (or type `/clcmage config`) to assign your preferred utility, defensive, and cooldown trackers (such as **Ice Block**, **Invisibility**, **Blink**, **Counterspell**, **Mirror Image**, **Evocation**, and **Mana Sapphire**) into any open slots on the 12-slot grid.
* **Check Scorch Assignment (Fire / FFB):** Scorch Mode is **OFF** by default so you don't waste GCDs when a Warlock is covering Shadow Mastery. If your raid lacks a Warlock and assigns you to Scorch, toggle it on instantly with `/clcmage scorch`.

### 2. During Boss Encounters
* **Follow the Center Queue:** Cast the large `NOW` icon and use slots `2` and `3` to anticipate upcoming **Hot Streak**, **Living Bomb**, **Missile Barrage**, or **Shatter** weaves.
* **Manage Cooldowns on Your Terms:** Watch the Right Grid for **Mirror Image**, **Combustion**, **Icy Veins**, **Arcane Power**, **Evocation**, **Mana Sapphire** *(charges shown in the bottom-right corner)*, and **Engineering Gloves**, firing them to match Heroism/Bloodlust, phase transitions, or threat resets.
* **Watch Living Bomb & TTD:** On pull (before TTD is certain), **Living Bomb** is suggested immediately. Once a mob or boss drops below the 12s known TTD cutoff, **Living Bomb** is automatically suppressed so you don't lose the final explosion.
* **Swap Smoothly Between Single-Target and AoE:** Casting **Blizzard**, **Flamestrike**, or **Arcane Explosion** *(Arcane)* switches the badge to `AOE` and calms the queue until you cast a single-target spell again.
* **React to Boss Casts:** Keep an eye on the top cast bar during encounters like Lich King—if the boss snaps to you for a spell or another targeted cast, the right-hand pill flashes red with **`>> YOU <<`** so you can **Blink** or move immediately.

---

## Slash Commands

All commands accept `/clcmage` or `/clcm`:

| Command | Description |
| :--- | :--- |
| `/clcmage config [tab]` | Open the 5-tab configuration window (`general`, `arcane`, `fire`, `ffb`, `frost`) |
| `/clcmage scorch [on\|off]` | Toggle Scorch Mode for Fire / Frostfire |
| `/clcmage test` | Toggle HUD preview mode for the active spec |
| `/clcmage lock` / `unlock` | Lock (click-through) or unlock HUD dragging |
| `/clcmage scale <0.5-2.0>` | Adjust overall HUD scale |
| `/clcmage vis <always\|combat\|target>` | Set when the HUD is visible |
| `/clcmage minimap` | Show or hide the minimap button |
| `/clcmage mana <5-80>` | Set the Mana Bar floor tick / Arcane conserve threshold |
| `/clcmage spec` | Re-run spec detection and print talent point breakdown |
| `/clcmage debug` | Print a live combat state, proc, TTD, and queue diagnostic snapshot |
| `/clcmage reset` | Reset HUD position and scale to defaults |

**Minimap Button Controls:** `Left-Click` opens Config · `Right-Click` locks/unlocks HUD · `Drag` moves the button around the minimap.

---

## Changelog

### v1.0.1
* **Arcane Blast 3.3.5a Mechanics Fix:** Removed the Cataclysm `-0.1s` cast-time reduction per simulated stack (3.3.5a stacks scale damage and mana cost only) and updated simulated Arcane Blast debuff duration from `6.0s` to `8.0s` with dynamic capture from the active player debuff.
* **Presence of Mind GCD Fix:** Updated `GetGCD()` to read live GCD duration and cache the last valid haste-scaled `Scorch` cast time so activating **Presence of Mind** no longer falls back to a hardcoded `1.35s` GCD during Bloodlust/Heroism or Icy Veins.
* **Frost 2-Stack Fingers of Frost Shatter Fix:** Fixed in-progress **Frostbolt** cast projection so casting Frostbolt with 2 FoF charges decrements to 1 charge mid-cast and immediately queues the instant Shatter weave (**Deep Freeze**, **Brain Freeze FFB**, or **Ice Lance**) in Slot 1.
* **Target `UNIT_AURA` & 25-Man Performance:** Added micro-throttled (`0.03s`) `"target"` `UNIT_AURA` handling for instant Living Bomb, Scorch, and Winter's Chill updates, and pooled aura, crit-lookup, simulation, and queue tables to eliminate per-tick table allocation churn.
* **UI & Options ASCII Cleanup:** Replaced UTF-8 dashes and guillemets across HUD alert banners, the cast-target pill (`>> YOU <<` / `--`), and Options headers with pure 7-bit ASCII to eliminate mojibake rendering issues.

### v1.0.0
* Initial release supporting **Arcane**, **Fire (TTW)**, **Frostfire (FFB)**, and **Frost** on WoW 3.3.5a (`Interface: 30300`), including the 3-slot predictive priority queue, 12-slot per-spec tracker grid (with Utility & Defensives), Heroism/Bloodlust-normalized TTD engine, Smart AoE Mode, optional Scorch Mode, and auto-hiding Target Cast Bar.

---

## Author

* **Author:** Copper
* **Client:** World of Warcraft 3.3.5a (`Interface: 30300`)
