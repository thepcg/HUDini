# How HUDini works

The engineering notes for HUDini: how each part works, which 12.x and Forever
quirks shaped it, and where to look in the code. The player guide is the
[README](../README.md).

## The grid

`HUD/Scan.lua` reads each action slot with `GetActionInfo`, resolves macros with
`GetMacroSpell` (or `GetMacroItem`), and sorts. Spells and items both count,
so food and water show up too, with their stack count.

Keybind order ranks the modifier first (none, Shift, Ctrl, Alt), then the key
(1-9, 0, -, =, F keys, mouse buttons, letters).

The icon layout **Rows: Action Bars 1-3** mirrors Action Bars 1-3: Action Bar 1 on row 1, Action Bar 2
on row 2, Action Bar 3 on row 3. An action bar never wraps, and an empty one
keeps its row, so Action Bar 3 never slides up into Action Bar 2's place. A
spell on two action bars shows on both rows.

The icon layout **Packed: selected bars** packs one stream from any of the eight bars and breaks a
row every `wrap` icons, up to `count`. A spell on two bars shows once, from
the lower bar. The Icons page reads the bars on screen by itself, or the ones
you check. Action Bar 1 is always read.

| Bar | Slots | Binding |
|---|---|---|
| Action Bar 1 | 1-12, or the page the game shows: 13-72 (Shift pages), 73-120 (Druid forms, Stealth) | ACTIONBUTTON |
| Action Bar 2 | 61-72 | MULTIACTIONBAR1BUTTON |
| Action Bar 3 | 49-60 | MULTIACTIONBAR2BUTTON |
| Action Bar 4 | 25-36 | MULTIACTIONBAR3BUTTON |
| Action Bar 5 | 37-48 | MULTIACTIONBAR4BUTTON |
| Action Bar 6 | 145-156 | MULTIACTIONBAR5BUTTON |
| Action Bar 7 | 157-168 | MULTIACTIONBAR6BUTTON |
| Action Bar 8 | 169-180 | MULTIACTIONBAR7BUTTON |

The grid is rebuilt out of combat only. Action bars do not change mid-fight,
and button registration should not run under the combat lockdown.

## Acting like a real action button

Each icon is a `CheckButton`, handed to `C_ActionBar.RegisterActionUIButton`
where the client has it. That lets the game drive the checked state and count
the icon for Assisted Combat.

| Behavior | How |
|---|---|
| Cooldown and GCD | `C_ActionBar.GetActionCooldownDuration(slot)` into `Cooldown:SetCooldownFromDurationObject` |
| Proc glow | `SPELL_ACTIVATION_OVERLAY_GLOW_SHOW` / `_HIDE`, matched by spell ID |
| "Press this next" | `C_AssistedCombat.GetNextCastSpell()`, asked every 0.15 s |
| Dim when unusable | `C_ActionBar.IsUsableAction(slot)` |
| Red when out of range | `C_ActionBar.IsActionInRange(slot)` |

Cooldown numbers are secret in combat. A `DurationObject` is the sealed box
the game hands out instead, and the Cooldown widget is the only thing that
opens it. The code never reads a number out of it.

## Buff time on icons

`Auras/IconTime.lua` counts a buff down on the icon that gives it. It matches by name,
so every rank of a self-buff lights its icon, and Forever's spell IDs never
matter. An item uses the spell it casts: food casts "Food", water casts
"Drink". Buffs with another name are paired in `Spells/BuffPairs.lua` and the
class files (Food also shows Well Fed; Arcane Intellect pairs with Arcane
Brilliance). `/hud auramap` adds your own. The time goes through
`C_UnitAuras.GetAuraDuration` into a second Cooldown on the icon, so it keeps
ticking when auras turn secret in combat.

## When the HUD shows

With "Hide when idle" on, the icons and your own bars show while any of these
is true:

- you are in combat
- your target is alive and you can attack it
- your health is below full
- your power is not at rest: mana or energy below full, or any rage left
- a tracked buff is off (5 minutes or more, or with no end, like a paladin
  aura). HUDini learns these per class the first time it sees the
  buff on you, from a spell on the HUD or any timed buff you cast on
  yourself (on a bar it does not read, or on no bar). `/hud buffs` lists them.
  One under 30 minutes, like Lightning Shield, counts only in a fight
- a weapon you hold has no weapon buff, once you know one (like a Shaman's
  Rockbiter Weapon). A shield, or anything with "Fishing" in its name, needs
  none
- you hold a fishing pole with no bait on it

Showing is instant. Hiding fades over 3 seconds (the "Fade out" slider; 0
hides at once). A target's bars show whenever you have a target, friendly
ones included. An unlocked HUD always shows, or you could never drag it.

## The two plates

Above the grid, your plate at the left and your target's at the right,
mirrored (`Bars/Layout.lua`). In each, from the top down:

1. **a header**: level, name, and health in percent
2. **health**. The target's is red when hostile, yellow when neutral, green
   when friendly, white when someone else tagged it. Yours has the damage trail
3. **power**, with the cast on top of it. The target's cast is yellow if you
   can interrupt it, gray if not
4. on your side, **mana** in a druid's form and the **class resource**
5. **a foot**: your pet's line, or your debuffs; your debuffs on the target

Target of target stands right of them, your party left. Between the plates
and the icons is experience, as wide as the widest row of icons (hidden at max
level). Under the icons are your pet's buttons.

With "Unlink the frames" on, your frame, the target's and its target's each
hang from a node of their own instead (`HUDini:Stand` in `HUD/Frame.lua`): a
frame of their size with its own scale and blue box, saved per class. What
belongs to a frame (auras, casts, alerts, clicks, your pet, your party) goes
along, as it is placed from the same node.

Health and power work by **passthrough**. `UnitHealth` and `UnitPower` can
return secret values, and `StatusBar:SetValue` is built to take them, so the
number goes straight from the game into the bar. The addon never reads it.

## Cast bars without reading anything

Three secrets sit inside a cast bar, and each one has its own door:

| Secret | Door |
|---|---|
| cast progress | `UnitCastingDuration(unit)` returns a `DurationObject`, fed to `StatusBar:SetTimerDuration`. The bar animates itself. |
| spell name | `FontString:SetText` accepts secret strings. |
| `notInterruptible` | `Region:SetAlphaFromBoolean(value, alphaIfTrue, alphaIfFalse)` |

You may not test a secret boolean, so the interruptible color cannot be an
`if`. Instead the target cast bar is two bars stacked, gray under yellow, on
the same timer. `SetAlphaFromBoolean` shows one and hides the other inside
the game.

HUDini never tests whether a cast is running either. `TryTimer` calls
`SetTimerDuration` inside a `pcall`. If the call takes, there is a cast; if it
throws, there is not. A `pcall` result is a plain boolean, safe to branch on.

## The resource bar

Read the aura, pass the stack count straight into the bar:

```lua
local data = C_UnitAuras.GetAuraDataBySpellName("player", resource.aura, "HELPFUL")
bar:SetMinMaxValues(0, resource.max)
bar:SetValue(data.applications)  -- passthrough: never read, compared or defaulted
```

`data` is a plain table, so testing it is safe. `applications` may be secret,
so it goes straight into the bar. Credit to `SenseiClassResourceBar` for the
approach. A class file can also name a power type, like combo points.

## Classes

What differs between classes is data, not logic. `Spells/Names.lua` is
the registry, and each file under `Classes/` registers one set of spell names.
Names, not IDs: one name covers every rank.

| Field | Used for |
|---|---|
| `interrupt` | the interrupt outline on the target cast bar |
| `dispel` | one spell per debuff type; the power bar takes the color of one you can remove |
| `purge` | a spell that takes magic buffs, or `{ spell, stealable = true }`, or `{ spell, enrage = true }` for an Enrage only (Tranquilizing Shot) |
| `keepUp` | the combat buffs: in a fight with none on, the first one you know shows by the health bar |
| `resource` | `{ aura = name, max = pips }` or a power type; nil for no resource bar |
| `auraMap` | extra buff names for an icon |
| `weaponBuff` | weapon buffs like Rockbiter Weapon |

Your own choices (in the options: interrupt, dispels, purge and combat buff on
the Alerts page, class resource on the Your class page) and the grid position are saved per
class in `HUDiniDB.classes`, and win over the class file.

Each of the nine classes has its file. `CONTRIBUTING.md` says how to change one.

## Learning from the code, or borrowing it

Every file opens with a block comment that says what it does and how. The
comments explain why, not just what. If you want one piece for your own
addon, here is where to look.

The folders are layers: a file uses only its own layer and the ones above it
in this table. A lower part never names a feature. It fires a hook or asks a
question (`Core/Hooks.lua`), and the feature listens.

| Folder | What it does |
|---|---|
| `Core`, `Locales` | helpers, hooks, modules that are fully off when off, saved settings and their migrations, the slash command, every player text |
| `Spells`, `Classes`, `Sound` | per-class spell data and saved choices, the spellbook, cooldowns; which sound plays |
| `Look` | colors, textures, fonts, the look of each bar |
| `HUD`, `Blizzard` | the anchor, the icons, when to show; hiding the game's frames, mouseover |
| `Bars` | health, power, cast, resource and XP bars, target text, clicks on a health bar |
| `Auras` | buff time on icons, rows of buffs and debuffs, tracked buffs, weapon buffs by tooltip, the game's watch on a buff in a fight |
| `Alerts` | one file for each alert: interrupt, dispel, purge, buffs off, ammo, pet, bait, pull range, sounds |
| `Timers` | cooldown timer bars, your debuffs on the target, buff timers, totems |
| `Feed` | the feed box, and its lines from chat, bags, money and XP |
| `Extras` | bag marks, moving the game's windows, the cursor ring, voice mutes and chat stamps |
| `Pages`, `Options`, `Debug` | HUDini setup, About, test mode, the options, `/hud debug` tools |

Patterns worth taking:

- **Secret-safe values**: `Plain()` in `Core/Util.lua`. One small function that turns
  a secret into `nil`, so no comparison can throw.
- **Passthrough bars**: `Fill()` in `Bars/Numbers.lua`. Hand a possibly secret number
  to `StatusBar:SetValue` inside a `pcall`, and never touch it.
- **Cast bars with no reads**: `CreateCastSet`, `TryTimer` and `RefreshCast` in
  `Bars/Casts.lua`. Two stacked bars and `SetAlphaFromBoolean`.
- **"Has it stopped changing?"**: the `SETTLE` block in `HUD/Visibility.lua`. When a value
  is secret, watch its events instead; no change for 6 seconds means at rest.
- **Reading a weapon buff from the tooltip**: `TooltipLines` and
  `HandBuffed` in `Auras/WeaponBuffs.lua`, for clients that answer "no enchant" wrongly.
- **Hiding a Blizzard frame without taint**: `Blizzard/Frames.lua`. It sets
  alpha and the mouse, or takes events off, and never writes a field on the
  game's frame. Edit Mode gets each frame back while it is open.
- **Mouseover without OnEnter**: `UpdateMouseover` in
  `Blizzard/Mouseover.lua`. 12.x forbids
  script handlers on protected frames, so a 0.1 s ticker asks `IsMouseOver`
  and sets alpha, which is not protected.
- **Secure click buttons over a frame that moves in combat**: `Bars/Clicks.lua`.
  The button hangs off UIParent at its bar's spot, never anchored to the
  bar, so the combat lock never spreads into the HUD. A state driver shows
  and hides it mid fight.
- **Moving Blizzard windows with hooks only**: all of `Extras/Windows.lua`. Copy the file,
  change the one `HUDiniDB.moveWindows` check in `Enabled()`, and call
  `ns.ApplyMover()` each time your setting changes. Without that call, turning
  it on takes effect only after a /reload.
- **A slash command each feature adds to**: `ns.AddCommand` in
  `Core/Commands.lua`. One call per command gives you the parser and
  `/hud help` for free.
- **Hooks with a closed list**: `Core/Hooks.lua`. A name that is not in the
  list is an error at load, so a typing mistake never fails in silence.
- **Options as plain data**: the building blocks in `Options/Kit.lua`
  (`Checkbox`, `Slider`, `Dropdown`, `Proxy`, `Under`, `GreyUnless`) over `Options/Form.lua`. A page is a list of rows with no word
  on how they look, for any addon that keeps its settings in one saved table.
  `Options/Window.lua` draws it, and nothing touches Blizzard's settings.
- **Defaults that grow**: `ns.defaults` and `FillDefaults` in
  `Core/Settings.lua`. A new
  setting gets its default without touching the ones you changed.

All files share one table, `ns` (the second value from `...`), so a borrowed
piece may call a helper from another file. Search for the name and copy that
too.

## Forever and 12.x notes

- Action slots and key bindings are plain values. Nothing there is secret.
- Forever returns your own health and power as secrets even out of combat,
  which is why "at rest" watches events (see the `SETTLE` block in
  `HUD/Visibility.lua`).
- Forever answers "no enchant" for a weapon buff or bait that is on, and the
  buff is not on you either. Only the weapon's tooltip shows it
  ("Rockbiter 3 (53 min)"). A line with the buff's first word counts as a
  weapon buff; a line ending in a time, like "(10 min)", counts as bait.
- `COMBAT_LOG_EVENT_UNFILTERED` errors on registration in 12.x, so HUDini uses
  no combat log.
- The version is typed only in `## Version:` of `HUDini.toc`; `Core/Util.lua` reads
  it into `ns.VERSION`, and `/hud version` prints it, so a test shows which
  build is running. The game reads the .toc only at start, so a new version
  needs a full restart, not `/reload`.

### The aura container: what works, and what the game refuses

12.1's `AuraContainer` and `AuraButton:SetApplicationBar` draw the
resource bar in a fight (TICK-0220). A fight hides your auras, so the
plain aura read (`C_UnitAuras.GetAuraDataBySpellName`) finds nothing, but
the game's own container still draws the buff, and its button fills a
StatusBar from the buff's stack count. HUDini reads nothing: the game shows
the button only while the buff is on. One rule decides if it works: the bar
must be part of the AuraButton from the start. Not seen in game yet:
TICK-0220 waits for DK's play; so far the test harness proves it.

1. **Allowed by the game's checks:** HUDini makes the StatusBar as the button's own child, in the
   slot's `initializeFrame`, and hands it to `SetApplicationBar` (`Bars/ResourceBar.lua`).
2. **Refused:** `SetApplicationBar` rejects a bar that is not a descendant
   of the AuraButton: `Blizzard_AuraContainerUtil.lua:279: bad object ...
   (must be a direct child or indirect descendent of owner)`.
3. **Refused:** you cannot move an addon bar into the button either:
   `SetParent(): Reparenting disallowed as child object would inherit
   forbidden aspects: UntrustedScriptExecution,
   UntrustedLayoutScriptExecution, AlwaysPropagateInput, ScriptedInput`.

The first resource bar tried steps 2 and 3 and stopped there. So: make the
bar in the button, never move one in. Out of a fight, the plain aura read
still draws the bar. The container is on only while your auras are hidden.
HUDini makes the container, its fill and its place only out of a fight. In
a fight it only switches the container on or off, and changes its spell
IDs, through `pcall`.

The same rules hold for the debuff timer bars (`Timers/DebuffWatch.lua`,
TICK-0218): one `CustomAuraContainerTemplate` container per debuff, on the
target, `HARMFUL|PLAYER`, limited to that debuff's spell IDs. Its icon, fill
and time text are the button's own children, made in `initializeFrame` and
handed to `SetIcon`, `SetDurationBar` and `SetDurationText`; the game fills
them, in a fight too. The containers are children of the HUD's anchor, put
at the timer bar holder's place, made and moved only out of a fight. Not
seen in game yet: TICK-0218 waits for DK's play. The missing glow and its
sound cannot use the container (it only draws a debuff that is there), so
in a fight they ask the game's Cooldown Manager viewers (`ViewerSays`,
`Auras/BuffState.lua`) and show nothing without an answer.
