# Back to the Grind: Per My Last Email

A top-down office-life RPG made with **Godot 4.8**. Theodore works a desk job,
pays a bill every Sunday, eats, sleeps, and settles arguments in the street with
his fists. The week is the pressure: a bill left unpaid grows.

## How to run

1. Install Godot **4.8** (the standard build; `project.godot` asks for it).
2. Open the Project Manager, click **Import**, and pick this folder
   (`top-down-battler-2d`).
3. Press **F5**, or the Play button.

There is nothing to download. The art, the theme and the sound are already in
`assets/` and `resources/`.

## Controls

| Key | Action |
|-----|--------|
| W A S D, or the arrow keys | Walk |
| Space or Enter | Talk, use, open |
| Esc or Tab | Pause menu |
| C | Phone |
| Esc | Back out of a menu |
| Mouse | Click any row |

The options screen rebinds the keys. In a fight, the arrows and Enter pick
**FIGHT**, **BAG** or **RUN**. A move row prints its power and hit chance, and
the RUN row prints the chance of getting away.

## The week

| System | What it does | Where the numbers are |
|--------|--------------|-----------------------|
| Clock | 24 game hours is 2 real hours at the default 5.0 speed | `scripts/autoload/game_clock.gd` |
| Wallet | Money is whole cents. A new run starts with **$150**, and every payment lands on a statement | `scripts/autoload/wallet.gd` |
| Bills | **$500** is due every Sunday at 12:00, from THE BILL COMPANY | `scripts/autoload/bills.gd` |
| Desk job | The office, Monday to Friday 9:00–17:00: a 60-minute shift of three sheets, $18 a sheet and $7 for a perfect sheet. The third shift of a day pays half | `scripts/economy/stamp_job.gd` |
| Needs | Food, drink and rest run from 0 to 100 and fall with the clock | `scripts/autoload/needs.gd` |

**A missed bill costs money, then the house.** Each Sunday that arrives unpaid
adds the new week's $500, a $50 late fee, and 5% interest on everything owed.
After four missed Sundays the house is sealed by THE BILL COMPANY: no bed and no
computer. The phone still works, so the BILLS app is the way back in. The desk
computer takes a payment too.

**A low need is a warning.** Under 25 a meter turns red. With a meter at zero he
walks at 80% speed and loses 2 HP every hour, down to 1 HP and never to zero.
Food and drink come from items. Rest comes from the bed in Theodore's house: one
night is eight hours, and the body pays for it.

## Fighting people

### Moves

| Move | Power | Hit chance | Learned at |
|------|-------|-----------|------------|
| Punch | 30 | 95% | level 1 |
| Kick | 40 | 85% | level 1 |
| Elbow Strike | 46 | 80% | level 3 |
| Headbutt | 55 | 72% | level 5 |
| Haymaker | 65 | 55% | level 8 |

- The table is `MOVES` in `scripts/battle/move_registry.gd`. The damage formula
  is in the same file.
- **A miss costs the turn.** A harder move hits harder and misses more often.
- Four moves go into a fight. Every move he has learned stays in his pool.
  **Pause menu → MOVES** puts one away and takes another out.
- A level adds a move when it reaches that move's level.

### Running away

- 35% in an even fight.
- Add 6% for every level he has over the enemy, take away 6% for every level
  under.
- Add 4% for every SPEED point over the starting 3.
- The result stays between 5% and 90%. All of this is
  `scripts/battle/flee_odds.gd`.
- **Success:** he is back in the area. No XP, no loot, and the enemy is not
  marked beaten, so he can walk off.
- **Failure:** the try costs the turn, and the enemy still swings.
- An opponent can refuse every try with `no_flee` in his own data.

### Weapons

The mart sells three weapons. Use one from the bag to hold it. The hero holds
one weapon at a time, and the weapon he was holding goes back in the bag. A
full bag refuses the swap, and the old weapon stays in his hands.

| Weapon | Attack bonus | Bag cells | Price |
|--------|--------------|-----------|-------|
| Rolled-Up Newspaper | +2 | 2x1 | $3.50 |
| Wooden Bat | +5 | 1x3 | $24.00 |
| Sledgehammer | +9 | 2x2 | $85.00 |

- The bonus adds to `Stats.attack()`, so the battle, the skill sheet and the
  status page show the same total. The status page shows it under EFFECTS as
  `HELD  <weapon> (+N ATK)`.
- A held weapon sits outside the bag grid. The battle's BAG list does not offer
  a weapon; hold it from the bag before the fight.
- The save keeps the held weapon in its own `weapon` field. An old save with no
  `weapon` field loads with bare hands.
- Each weapon is a `.tres` file in `resources/items/` with `custom_data` keys
  `weapon` (its own id) and `attack_bonus`. The rules are in
  `scripts/autoload/inventory.gd`, and the status line uses
  `Inventory.held_weapon_text()`.

### Standoff items

Before a fight in the town, the standoff menu offers FIGHT, SOCIAL SKILLS, USE
ITEM and LEAVE. Two items work only there. The standoff's USE ITEM list shows
them; the bag screen and the battle bag do not offer a USE for them.

| Item | What it does | Bag cells | Price |
|------|--------------|-----------|-------|
| Water Balloon | Adds +3 to the next phrase roll, then is spent | 1x1 | $2.50 |
| Smoke Bomb | Ends the standoff with no fight and no mark | 1x2 | $6.00 |

- The water balloon bonus shows on the phrase list as `ROLL +3` and raises the
  chance of passing. It is spent on the next phrase roll, pass or fail, and it
  is cleared when he leaves the area. A second balloon replaces the bonus.
- The smoke bomb ends the standoff on its own line. No battle starts, the
  relationship does not change, and the enemy gets no rest mark, so he can be
  fought again.
- The rules are in `scripts/social/standoff_items.gd`. The item files carry
  `custom_data` key `standoff_bonus` for the balloon or `standoff_escape` for
  the smoke bomb. `effect.message` is the line the player reads.

### The skill sheet

`scripts/autoload/stats.gd` holds seven attributes. A level gives two points,
and a point changes a live number:

| Attribute | What it changes |
|-----------|-----------------|
| STRENGTH | Melee damage |
| INTELLIGENCE | XP from every task and fight |
| SPEED | Dodge chance, and the chance to run |
| ENDURANCE | Max HP, damage taken, and stress |
| CHARISMA | Shop prices, both ways |
| WILLPOWER | Stress |
| LUCK | Critical hits |

### Loot

A street win pays $5 to $18 in whole dollars. One fight in four leaves an item as
well. Takeda's duel, the mission boss, pays $30 to $50 and drops no item. The
Auditor's mini boss fight pays $25 to $40 and drops no item, and The Boss pays
$60 to $90 with no item. The table is `scripts/battle/enemy_loot.gd`, keyed by
the enemy's name.

## Places

- **The town** (`overworld.tscn`) and **the city street** (`city1.tscn`), where
  people stand and fights start.
- **The office**, where the stamp desk, the shredder and the computer are.
- **The mart**, for food, drink, outfits, weapons and standoff items.
- **The casino**, for the slot machines.
- **Theodore's house**, for the bed and the desk computer.

`scripts/scene_manager.gd` names every area and opens the one a save points at.

## Side missions

### Takeda and the Family Blade

Takeda, a samurai, stands on the grass beside the plaza in the town. Talk to him
and he asks Theodore to find his lost family blade. The blade lies by the
fountain in the city street. Bring it back and the talk ends on his question:
how should he repay you? The answer picks the ending.

- The item is the **Family Blade**, a 2x1 key item worth nothing. The bag says
  what it really is: a butter knife with TAKEDA written on the handle in marker.
- The mission has four states: not asked, asked, blade in the bag, done. The
  rules ask the bag and `Game.flags` (`samurai_asked`, `samurai_done`,
  `samurai_outcome`, `samurai_duel_won`), so no new save block is needed. The
  pickup is the `FamilyBlade` node in `scenes/city1.tscn` and saves itself as
  `pickup_family_blade`.

**The four endings** (`scripts/world/samurai_quest.gd`), asked through the
dialogue box's answer grid:

| Ending | What happens | Pay | Goodwill |
|--------|--------------|-----|----------|
| PLAY ALONG | He keeps believing. The blade goes above the toaster. | $40 | +5 |
| TELL THE TRUTH | He already knows, and chooses to be a samurai anyway. | $20 | +2 |
| BEG FOR IT | Only offered after the phrase is learned at the Spam Academy. One social roll (DC 12): great $80, good $50, bad $20. | $20 to $80 | +5, +4 or -2 |
| DUEL | He challenges Theodore to prove it with his fists. | $30 to $50 fight loot and 60 XP | +3 |

- **The duel** is the mission's optional boss fight: `TAKEDA_BOSS_STATS` in
  `scripts/overworld_controller.gd` (level 4, 130 HP, `no_flee`). Winning writes
  `samurai_duel_won` through the opponent's `win_flag`; `settle()` finishes the
  mission when the town loads. A lost duel leaves the mission open and the blade
  in the bag. His battle art is `assets/battle/takeda_front.png`, built from the
  same drawing by `tools/samurai_battle.py`.
- **BEG FOR IT** is the first request phrase. It is taught on the Spam Academy
  page on the phone (WEB, then spam-academy.biz, then LEARN: BEG FOR IT). A
  lesson phrase joins the phone's learned list but not the standoff SOCIAL
  SKILLS list: it is offered only where an NPC holds something the hero wants.
  Takeda's hand-in is the first such place. Phrase data and learning are in
  `scripts/social/phrases.gd`.
- Takeda never swears. The lines and the rules are in
  `scripts/world/samurai_quest.gd`.
- The town body and talk portrait come from `tools/SamuraiNPC.png` through
  `tools/samurai_sprite.py`; the battle view through `tools/samurai_battle.py`.

### The company boss arc (office thefts)

After the player's first Friday payday (Friday 17:00 on the run's first work
week), a letter from **THE BOSS** joins the phone's MAIL and the computer's
MAIL: `A word about your future`. The letter says office supplies and the
petty-cash box are gone from the supply room, puts Desk 4 on the list, and
orders two tasks to prove Theodore is not a thief. Opening it starts the arc.

- **The three ordered steps:**
  1. **REPLY ALL** (`boss_step_replyall`) on the desk computer: the company
theft thread in the computer's MAIL app. Right replies clear each mail; wrong
replies add HR or SECURITY to CC and cost 10 clock minutes. One mail mentions
the gap in the supply-room log. The rules are `scripts/world/reply_all_job.gd`.
  2. **THE SHREDDER** (`boss_step_shredder`) at the office copy corner (the
station near `SHREDDER_MAP` in `scripts/office.gd`): sort the pending forms,
SHRED routine pages and KEEP the ones that matter. A wrong tray costs 10 clock
minutes. The last form is the reveal: STOCK REMOVAL, authorized by THE AUDITOR
and approved by THE BOSS, with `Responsible party: Desk 4 — Theodore.` The
rules are `scripts/world/shredder_job.gd`; the screen is
`scripts/ui/shredder_screen.gd`.
  3. **THE AUDITOR** (`boss_step_auditor`): once both mini missions are done,
the Auditor waits on the city street outside the office. He is not in the city
before REPLY ALL and THE SHREDDER are complete. His talk admits the two-man
theft and the frame-up; the fight queues behind it. He is a level 3 mini boss
with 90 HP, attack 12, defense 9, speed 8, Punch and Kick, `no_flee`. His win
writes the step flag through `win_flag`, and the Boss then waits at the town
plaza.
- **The boss fight:** `BOSS_STATS` in `scripts/overworld_controller.gd` (level
  5, 150 HP, `no_flee`) uses `assets/battle/boss_front.png` in Takeda's 195 px
  battle-view layout. His intro is the form showdown. A win writes
  `boss_fight_won` through `win_flag`; `settle()` closes the arc when the town
  loads and pays the reward once:
  - 150 XP through `Game.gain_exp`;
  - the **PER MY LAST EMAIL** phrase (`scripts/social/phrases.gd`), a standoff
  phrase learned with `PHRASES.learn()`;
  - the **Signed Stock Form** item (`resources/items/stock_removal_form.tres`),
  a key item that adds +2 attack through `Inventory.carried_attack_bonus()` and
  `Stats.attack()` for as long as it stays in the bag.
  Talking to the Boss after that shows the follow-up scene: the missing stock is
a clerical error, the Boss and the Auditor are fired, new faces are yet to be
seen, and Theodore's name is clear. A beaten boss is never fought again.
- **The stamp desk stays normal work:** a paid shift never completes a step.
- The rules and lines are `scripts/world/boss_arc.gd`. The states are `NEW`,
  `MAIL`, `MISSION`, `READY` and `DONE`, read from `Game.flags`
  (`boss_email_opened`, `boss_step_replyall`, `boss_step_shredder`,
  `boss_step_auditor`, `boss_fight_won`, `boss_arc_done`, `boss_outcome`), so
  no new save block is needed.
- **Voice:** at most two Tier 3 words per scene. Takeda stays a random side
  mission with no link to the arc.
- **Loot:** `The Boss` pays $60 to $90 and `The Auditor` pays $25 to $40; both
drop no item (`scripts/battle/enemy_loot.gd`).
- The Boss art comes from `tools/BossNPC.jpg` through `tools/boss_sprite.py`
  (town body and talk portrait) and `tools/boss_battle.py` (battle view). The
  Auditor's art comes from `tools/AuditorNPC.jpg` through
  `tools/auditor_sprite.py` (street body and portrait) and
  `tools/auditor_battle.py` (battle view).

## Sound

The title screen plays `assets/audio/MainMenuMusic.wav` on its own menu player.
Gameplay music is the `Music` autoload. It keeps one song playing through every
scene except the title screen, across area changes and while a menu pauses the
game, and stops when the title comes back. Both follow the options screen's
MASTER VOLUME slider. `Music` plays 6 dB under the full level (`MUSIC_DB` in
`scripts/autoload/music.gd`).

The office plays a quiet ambience bed, `assets/audio/office_ambience.wav`,
built by `tools/make_office_ambience.py`. It loops under the gameplay music and
follows the Master volume slider. The boss loop and the office music loop are
on hold until the boss fight is playable.

Each area can play its own track. The table is `AREA_TRACKS` in
`scripts/autoload/music.gd`: one row per scene for the town, the city street,
the mart, the casino and battles. An empty row, or a scene with no row (the
office, the house, the opening scene), plays `DEFAULT_TRACK`, which is
`assets/audio/andorios-arcade_music.mp3` today. Going to an area with the same
track keeps it playing without a restart; a row with a different track switches
when that area opens. A missing file falls back to the default track with a
warning. Looping is set for mp3, ogg and wav files.

## The phone and the computer

Press **C** for the phone. Every app reads live game state: the bank shows the
wallet, the bills app pays what is owed, the calendar reads the clock, the map
draws the town. The computer on the desk has mail and the same bill screen.

The mail list starts with three letters. After the first Friday payday, the
boss's letter joins it in both apps and opening it starts the boss arc. While
REPLY ALL is the open task, the computer's MAIL app shows a `COMPANY THREAD .
REPLY ALL` row above the letters; it opens the theft thread minigame. The Spam
Academy site under WEB can teach **BEG FOR IT** as a free lesson. The
phone's PHRASES app lists what Theodore knows and what is still locked, and a
learned lesson moves from the locked list to the learned list. The boss arc's
reward phrase, **PER MY LAST EMAIL**, is learned when the arc closes.

## Saving

`scripts/autoload/save_system.gd` writes JSON to the user save folder. Each
system saves its own block: `game_clock`, `wallet`, `bills`, `needs`, `stats`,
`inventory`, `relations`, `calendar_events` and `phone`. A save made before a
system existed still loads: that system keeps its starting values.

## Project layout

```
top-down-battler-2d/
├── project.godot        # name, autoloads, input map, window
├── scenes/              # 14 scenes: main menu, intro, the areas, the battle
├── scripts/
│   ├── autoload/        # the shared systems (see below)
│   ├── battle/          # move table, loot table, run odds, battle screen
│   ├── economy/         # the desk job, the shop, the slots
│   ├── items/           # item data, the bag's entries, combining
│   ├── social/          # phrases and the social check
│   ├── time/            # the clock's schedules
│   ├── ui/              # every screen and readout
│   └── world/           # day and night, lights, doors
├── tools/               # the probes and the play test
├── resources/           # the retro theme, item resources, the night gradient
└── assets/              # art, maps, menu images, audio
```

## Autoloads

Seventeen scripts run for the whole game, in this order:

1. **Game** - stats, moves, location, flags, the battle signals.
2. **EventBus** - the one channel for events no system should own.
3. **GameClock** - time, weekdays, seasons.
4. **CalendarEvents** - the dates on the calendar.
5. **Wallet** - the balance, the statement, the money chip.
6. **Bills** - the Sunday bill, the late fees, the seal.
7. **Needs** - food, drink, rest, and the meters on the street.
8. **ItemDB** - every item in the game.
9. **Inventory** - the bag and what it holds.
10. **Stats** - the seven attributes and the fight numbers they make.
11. **Relations** - how the people of the town feel about him.
12. **SaveSystem** - collects each system's block and writes the file.
13. **SceneManager** - opens an area, starts a fight, and brings him back.
14. **Settings** - keys, volume, fullscreen, time scale.
15. **PauseMenu** - the menu, BAG, STATUS, SKILLS, MOVES, SAVE, SETTINGS.
16. **Phone** - the phone and its apps.
17. **Music** - the looping gameplay track; the title theme stays on its menu.

## Adding content

**A move:** add a row to `MOVES` in `scripts/battle/move_registry.gd` with its
power, its hit chance and the level that teaches it. Nothing else is needed.

**An enemy:** give him the fields the battle reads:

```gdscript
{
    name: "Opponent Name",
    level: 5,
    max_hp: 120,
    current_hp: 120,
    attack: 18,
    defense: 14,
    texture: preload("res://assets/sprites/...png"),
    moves: ["Punch", "Kick"],
    no_flee: false,   # true and RUN always fails
}
```

His pay and his drop go in `scripts/battle/enemy_loot.gd`, keyed by that exact
name.

**An item:** add a `.tres` file under `resources/items/`. `ItemDB` loads every
`ItemData` file in that folder. Put its effect in `item_effect.gd` if it does
something.

**A weapon:** give the item
`custom_data = {"weapon": "<its own id>", "attack_bonus": N}` and list it in the
shopkeeper's `stock` or the mart's stock list.

**A standoff item:** give the item `custom_data = {"standoff_bonus": N}` or
`{"standoff_escape": true}`, set `effect.message` to the line the player reads,
and list it for sale.

**A quest item:** set `key_item = true` and `category = 1` on the `.tres` so it
cannot be sold or dropped, and place a `WorldPickup` in the area's scene with its
`item_id` and a fixed `pickup_id`.

**Music:** put the track in `assets/audio/` (mp3, ogg or wav) and write its path
in that area's row of `AREA_TRACKS` in `scripts/autoload/music.gd`:

```gdscript
"res://scenes/overworld.tscn": "res://assets/audio/town_theme.mp3",
```

An empty row or an unlisted scene plays `DEFAULT_TRACK`. The title theme lives
on `scenes/main_menu.tscn`, so it never overlaps the gameplay song.

## Tests

`tools/` holds probes: small scenes that build the real systems, check the
numbers and print one result line. The play test walks the game. Run one like
this, from inside `top-down-battler-2d/`:

```
cp project.godot ../.tmp/pg.bak
sed -i '/^PauseMenu=/a SysProbe="*res://tools_probe.gd"' project.godot
cp tools/probe_battle_payout.gd tools_probe.gd
godot --headless --path .
cp ../.tmp/pg.bak project.godot && rm -f tools_probe.gd tools_probe.gd.uid
```

`PROBE ===== RESULT: 0 failed checks =====` is a pass. `probe_moves`,
`probe_battle_payout`, `probe_bill_company`, `probe_needs`, `probe_social`,
`probe_samurai`, `probe_boss_arc`, `probe_music` and `playtest` cover the
systems this document describes.

## Technical notes

- Godot 4.8, GDScript only. No C++ modules, no plugins.
- The window is 640x480 with `canvas_items` stretch and `keep` aspect, so it
  scales to any window without stretching the art.
- The art is PNG in `assets/`, drawn at the size the game uses. The night tint
  and the menu theme are `.tres` resources in `resources/`.
- Game logic keeps out of the UI: the battle controller owns the turns and asks
  `scripts/battle/` for its tables.

## Not built yet

- Spoken phrases inside a battle. The phrase list and the social check exist in
  the town standoff (`scripts/social/`), and the battle itself does not use them
  yet.
- A party of other fighters. Theodore fights alone.

## License

Free to use, modify, and distribute. Have fun making your own.
