# Controls: every action and its default binding

The pad and keyboard layout is the player's (Controller screen, decisions G-1230…G-1234). This
page lists what can be bound, the defaults (the same events the game registered before remapping
existed: `ControlActions` and `DriveInput` tables), and what cannot be rebound and why. Touch never
goes through the InputMap (`TouchControls` tracks fingers itself), so remapping cannot affect it.

Code: `src/input_remap/` (`InputRemap` rows, swap, presets, saving, `apply()` into the InputMap;
`StickResponse` dead zones, curves, look speeds, trigger threshold, rumble; `InputIds` input ids
and labels), `src/ui/controller_tuning/` (the screen, drawn glyphs). Saved in the save file's
section `chennai-input-remap-v1`.

## Rebindable rows

Pad names are Xbox-style; PlayStation-style hints draw cross, circle, square, triangle, L1/R1/L2/R2.
"Live in" is where the action is read; a rebind swaps only with a row live in the same mode.

### On foot
| Row | Action(s) | Pad default | Keys default | Live in |
|---|---|---|---|---|
| Move | `pad_move_*` | left stick | W A S D, arrows (fixed) | foot |
| Look | `pad_look_*` | right stick | mouse (fixed) | foot |
| Action / enter | `player_action` | A | E | foot |
| Jump | `player_jump` | X | Space | foot |
| Hit | `player_hit` | B | F | foot |
| Fire | `player_fire` | RB | R | foot |
| Weapon | `player_weapon` | Y | Q | foot |
| Run | pad `player_run_toggle`, keys `player_run` | L3 (toggle) | Shift (hold) | foot |
| Kick | `player_kick` | none | K | foot |
| Block | `player_block` | none | B | foot |
| Dodge | `player_dodge` | none | X (also Ctrl) | foot |
| Crouch | `player_crouch` | none | Z | foot |
| Lock-on switch | `player_lock_switch` | D-pad left | T | foot |
| City map | pad `pad_map`, keys `open_map` | D-pad up | M | foot, driving |
| Jobs | `pad_jobs` | D-pad down | none (no key action) | foot, driving |
| Phone | pad `pad_phone`, keys `open_phone` | D-pad right | J | foot, driving |

### Driving
| Row | Action(s) | Pad default | Keys default | Live in |
|---|---|---|---|---|
| Steer | `pad_steer_*` (new: its own pair so Southpaw can steer with the right stick) | left stick | A D, arrows (fixed, `drive_left/right`) | driving |
| Gas | `drive_gas` (analogue) | RT | W (also Up) | driving |
| Brake / reverse | `drive_brake` (analogue) | LT | S (also Down, Space) | driving |
| Handbrake | `drive_handbrake` | X | X | driving |
| Horn | `drive_horn` | Y | H | driving |
| Exit vehicle | `drive_exit` | B | E (also Enter) | driving |
| Camera view | `camera_view` | View | C | driving, train cab (its view button) |
| Look back | `look_back` | LB (also R3) | V | driving |
| Bus doors | `drive_doors` | RB | G | driving |
| Driver view | `driver_view` | D-pad left | N | driving |

### Train cab
| Row | Action | Pad default | Keys default |
|---|---|---|---|
| Notch up | `cab_notch_up` | D-pad up (also RT) | W (also Up) |
| Notch down | `cab_notch_down` | D-pad down (also LT) | S (also Down) |
| Horn | `cab_horn` | Y | H |
| Vigilance handle | `cab_handle` | A | Space |
| Emergency brake | `cab_emergency` | X | X |
| Leave cab | `cab_leave` | B | E |

"Also" inputs are the old second bindings. They stay while no row live in the same mode takes them
as its own (give R3 to DOORS and LOOK BACK keeps only LB; take it back and R3 returns).

## Not rebindable, and why
| What | Inputs | Why |
|---|---|---|
| Pause | Start, Esc | Always reachable, so a layout can never lock the player out of the menus. Reserved in every mode. |
| Menu accept and back | A / Enter / Space, B / Esc (`ui_accept`, `ui_cancel`) | Menus need fixed keys; B also closes the map, phone and dialogs first (`GamepadWiring`). |
| Menu focus | D-pad, left stick, arrows (`ui_*`) | Godot's defaults; the D-pad's play actions are separate. |
| Full map buttons | RB/LB zoom, X pick, Y recentre (`map_*`) | Only while the map is open, over the game; fixed like menu keys. |
| Walking keys | W A S D, arrows | One press cannot capture four directions; reserved on foot. The sticks can be swapped. |
| Steering keys | A D, arrows | Same; reserved while driving. |
| Mouse look | right mouse button held | Not a key or pad input. |
| Job board key | none | The game has no keyboard action for it yet (adding one means a change to `main.gd`). |

While a row listens, Start, Esc and Android Back cancel; B and View can be bound (they are play
buttons too). A stick row takes a stick push (or L3/R3 for that stick).

## Stick and trigger tuning (defaults are the old numbers)
| Setting | Range | Default | Used by |
|---|---|---|---|
| Left stick deadzone | 0-40 % | 12 % | walking (`PlayerRig` via `StickResponse.move_for_walk`), steering (`DriveInput`); the pad takes over from the keys and pans the map past dead zone + 8 % (the old 0.2) |
| Right stick deadzone | 0-40 % | 15 % | looking (`PlayerRig`) |
| Response curve | Linear, Dynamic, Precise | Linear | both sticks |
| Look speed, horizontal / vertical | 25-200 % | 100 % / 100 % | right stick look, on top of the pause menu's look sensitivity |
| Trigger threshold | 5-60 % | 15 % | where GAS and BRAKE start; a trigger used as a button presses at 50 % or at the threshold if higher |
| Rumble strength | 0-100 % | 100 % | pad rumble (`HapticsPlan`); 0 is off. The phone's own buzz follows the Vibration setting only |

Presets: Default (the above), Southpaw (move and steer on the right stick, look on the left),
Racer (handbrake B, exit Y, horn X, Dynamic curve), Precision (dead zones 8 % / 6 %, look 60 % /
55 %, Precise curve). A preset keeps the player's trigger threshold, rumble and hint family.

The approved prototype's Default used the Dynamic curve, look vertical 90 %, trigger 20 % and
rumble 60 %; the game keeps its old numbers as the defaults so nothing changes for a player who
never opens the screen (G-1231).
