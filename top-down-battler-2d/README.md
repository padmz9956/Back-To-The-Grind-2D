# Top Down Battler RPG

A Pokemon-style top-down battler built in Godot 4.0 where people fight each other instead of creatures! Features grid-based movement, NPC interaction with dialogue, and a turn-based battle system.

## How to Run

1. Open Godot 4.0+
2. Click "Import" and navigate to this folder (`top-down-battler-2d`)
3. Click "Run" (F5) or use the Play button in the toolbar

No external assets required - all visuals use built-in ColorRect nodes!

## Controls

### Overworld
| Key | Action |
|-----|--------|
| W/Up Arrow | Move Up |
| S/Down Arrow | Move Down |
| A/Left Arrow | Move Left |
| D/Right Arrow | Move Right |
| Space or Enter | Interact with NPCs/Objects |

### Battle
- Click on move buttons to select your attack
- Turn order is automatic based on speed stats

## Game Features

### Movement System (Pokemon-style)
- Grid-based tile movement (32px tiles)
- 4-directional walking with facing detection
- Smooth animation between grid positions
- Collision with walls and objects

### NPC Interaction
- Walk up to NPCs and press Space/Enter
- Dialogue system displays character names and lines
- Some NPCs trigger battles when spoken to
- Multiple dialogue lines per conversation

### Battle System (People vs People)
- Turn-based combat like Pokemon but humans fighting
- Stats: HP, Attack, Defense, Speed, Level, Experience
- Move selection with different damage values:
  - **Punch** (30 base power)
  - **Kick** (40 base power)
  - **Headbutt** (50 base power)
  - **Elbow Strike** (45 base power)
- Pokemon-style damage formula with level, stats, and random variance
- XP rewards after victory
- Level-up system that increases all stats

### Party System
- Multiple characters can join your party
- Active fighter is selected automatically
- Party members heal between battles

## Project Structure

```
top-down-battler-2d/
├── project.godot          # Godot project configuration
├── icon.svg               # Game window icon
├── README.md              # This file
├── scenes/                # Scene files (.tscn)
│   ├── main_menu.tscn     # Title screen with New/Load/Quit
│   ├── overworld.tscn     # Main game map with player and NPCs
│   ├── battle.tscn        # Turn-based combat interface
│   ├── player.tscn        # Player character template
│   ├── npc.tscn           # NPC character template
│   └── dialogue_box.tscn  # Dialogue UI overlay
├── scripts/               # GDScript files (.gd)
│   ├── main_menu.gd       # Menu logic and scene transitions
│   ├── overworld_controller.gd  # Map management, NPC spawning
│   ├── player_character.gd      # Movement and input handling
│   ├── npc_character.gd         # NPC interaction and dialogue
│   ├── battle_controller.gd     # Combat logic and turn management
│   ├── dialogue_box.gd          # Text display system
│   └── autoload/          # Global singletons (loaded at startup)
│       ├── game.gd        # Game state, party, player stats
│       └── save_system.gd # JSON-based save/load functionality
├── assets/                # For future sprite/tile art
│   ├── sprites/           # Character and object images
│   └── tiles/             # Map tile graphics
```

## Autoloads (Global Singletons)

Two scripts run throughout the entire game:

1. **Game** - Holds all global state including player stats, party members, current location, flags for story progression, and signals for scene transitions.

2. **SaveSystem** - Handles saving/loading game data to JSON files in the user's save directory. Supports New Game and Load Game from the main menu.

## Adding Your Own Content

### Creating a New NPC
1. Duplicate an existing NPC node in your overworld scene
2. Set `npc_name` to their name
3. Add dialogue lines to the `dialogue_lines` array
4. Optionally set `triggers_battle = true` and provide `battle_opponent_data`

### Creating a New Battle Opponent
Provide a dictionary with these fields:
```gdscript
{
    name: "Opponent Name",
    level: 5,
    max_hp: 120,
    current_hp: 120,
    attack: 18,
    defense: 14,
    speed: 11,
    moves: ["Punch", "Kick", "Headbutt"]
}
```

### Adding New Moves
Add the move and its power to the `MOVES` table in `scripts/battle/move_registry.gd`. Add the move name to any character's `moves` array.

## Future Enhancements (Ideas)

- Sprite animations for walking/battle attacks
- Tilemap-based level design with walls, doors, items
- Multiple party members in battle (tag-team fights)
- Inventory system for healing items and equipment
- More complex NPC dialogue with branching choices
- Boss battles with unique mechanics
- Sound effects and background music
- Visual damage numbers during combat
- Status effects (poison, stun, etc.)

## Technical Notes

- Built for Godot 4.0+ using the new Scene format (.tscn)
- Uses GDScript exclusively - no C++ modules required
- No external dependencies or asset imports needed to run
- Resolution: 640x480 with canvas_items stretch mode (scales to any window size)

## License

Free to use, modify, and distribute. Have fun making your own top-down battler!
