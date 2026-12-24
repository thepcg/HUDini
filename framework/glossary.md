# Glossary

One fixed word for each thing in player-facing text: option labels, tooltips, chat lines, README, CHANGELOG, store pages. Code names may differ. A new term is added here in the same change that first uses it.

| Use | Meaning | Do not use |
|---|---|---|
| HUD | The whole HUDini display at the center of the screen. The texts also say "main HUD" and "display" | frame (for the HUD), UI |
| icon grid | The rows of action icons in the HUD. "Buttons" is fine for the game's own action, bag and addon buttons | buttons (for icons), bar (for icons) |
| action bar | One of the game's own action bars | bar alone |
| bar | A health, power, cast or XP bar | |
| interrupt | The spell that stops a cast, and the alert for it | kick, kickable |
| proc glow | The glow when a spell becomes ready from a proc | glow alone |
| buff | A helpful effect, in the game's own sense. For HUDini's own kinds, use one of the four rows below | your buff (for a tracked buff) |
| combat buff | A buff you keep on in a fight: your class file's, or your pick on the Alerts page (for a Mage: Arcane Intellect). The "Combat buff is off" alert shows the one to cast | class buff, keep-up, keep up |
| shield | A protective spell from your class file that you put up for a fight (for a Mage: Ice Barrier, Mana Shield). The "Shield is off" alert shows the one to cast. It has its own row, apart from the combat buff (TICK-0260) | defensive buff, absorb buff |
| tracked buff | A buff of 5 minutes or more, or with no end (a paladin aura), that HUDini saw you cast, and now watches (for example Arcane Intellect). `/hud buffs` lists them. The options call them "learned buffs" ("Clear learned buffs"); both are fine | keep-up, keep up, long buff, class buff |
| weapon buff | A temporary weapon enchant (poison, oil, imbue) | weapon enchant |
| missing item | An item you can make or need for a spell (a Mana Gem, a Soul Shard) when your bags hold none. Its alert is an icon by your health bar, out of a fight (TICK-0182). A box or row names the item: "Missing item: Mana Gem" | conjured item, reagent alert, out of (for the alert) |
| pet alert | The icon left of your health bar with the spell your pet needs: Revive Pet or Feed Pet out of a fight, or the call or summon spell while no pet is out (TICK-0192). For a class whose file has a pet: the Hunter and the Warlock. Saved per class; on until you turn it off. The row is "Pet alert" under Pet on the Alerts page | pet reminder, demon alert |
| weapon buff alert | The weapon buff's icon by your health bar, out of a fight, when a weapon you hold has no weapon buff (TICK-0250). For a class whose file has weaponBuff: the Rogue and the Shaman. Saved per class; on until you turn it off. The row is "Weapon buff alert" under Buffs on the Alerts page, with "Weapon buff sound" under it | weapon buff reminder, weapon enchant alert |
| objective list | The game's list of tracked quests, achievements and other goals, on the right side of the screen (Edit Mode calls it the Objective Tracker). "Hide the game's objective list" under Game frames hides it (D-053) | quest tracker |
| ammo alert | "No ammo" at any time, left of your health bar while you use a bow, gun or crossbow (TICK-0193); a Hunter also gets "Low ammo" out of a fight (TICK-0236). Either one shows the HUD for a few seconds. Saved per class; on for Hunters until you turn it off. The row is "Ammo alert" under Ammo on the Alerts page, for a Hunter, a Warrior and a Rogue only (TICK-0241) | quiver alert, arrow alert |
| ready glow | The glow on a spell's icon on the HUD when its cooldown ends: in a fight until you cast it or the fight ends, out of a fight for 5 seconds. Picked per spell under Cooldowns on the Your spells page (D-048) | cooldown glow |
| ready alert | A spell's ready glow and its sound together, as HUDini setup's class step picks them ("Ready alert: Evocation"). In Options they are two controls of the spell's row, Ready glow and Sound | bell (for a ready alert), chime, ding, ready sound |
| timer bar | A bar under the HUD that drains while a spell's cooldown runs, while your debuff lasts on your target, or while a buff lasts on you, with the spell's icon on the left. Picked per spell under Cooldowns, per debuff under Your debuffs, or per buff under Buff timers, on the Your spells page | cooldown bar, DoT bar |
| buff timer | A timer bar for a buff on you (a seal, Righteous Fury, a blessing). A row under Buff timers on the Your spells page; "Add a buff timer" adds one by name or spell ID (TICK-0275) | seal timer (for the row), buff bar |
| your debuff | A debuff you put on an enemy: a sting, a curse, a damage over time spell (Serpent Sting, Corruption, Rend). The class file lists them; each gets a row under Your debuffs on the Your spells page (TICK-0218, D-058) | DoT (in player text), my debuff, own debuff |
| missing glow | The glow on a spell's icon on the HUD while your target is an enemy you can attack, alive, without your debuff. In a fight only when the game's Cooldown Manager tracks the debuff. Picked per debuff under Your debuffs (D-058) | debuff glow, absent glow |
| execute spell | A spell you can use only while your target's health is low: a Warrior's Execute, a Paladin's Hammer of Wrath. The class file lists them; each one you know gets a row under Execute spells on the Your spells page (TICK-0280, D-062) | execute skill, finishing move |
| usable glow | The glow on an execute spell's icon on the HUD while the game says you can use it on your target. On until you turn it off; picked per spell under Execute spells (D-062) | execute glow, low health glow |
| pull spell | The spell you start a fight with on an enemy, picked on the Alerts page (TICK-0264). Its range decides when your target is in range or out of range | opener, pull ability |
| in range | Close enough for a spell to reach your target. The in range sound plays when your target comes in range of your pull spell, out of a fight | within range, in-range |
| out of range | Too far for a spell to reach your target, or for you to reach a friendly player. The out of range sound plays when your target leaves the range of your pull spell, out of a fight | out-of-range |
| texture | The image that fills a bar. Bar texture on the Whole HUD page sets it for every bar; each bar's texture button may pick another. "Same as Bar texture" follows Bar texture | skin (for a texture), style (for a texture) |
| gradient | A fade of a bar's color along its fill: Off, Darker, Lighter or To a color. Picked in a bar's texture button, with its texture | fade (for a gradient), shading |
| custom texture | An image file of your own, added in the Custom texture window, then picked in any bar's Texture list by its name | custom skin |
| sell mark | A thin colored edge on the icon of gear in your bags that you may want to sell to a vendor (DK, 2026-12-18). Copper: "Mark common gear to sell", white armor and weapons. Rose: "Mark soulbound gear you do not need", soulbound gear your class cannot use, that is not your armor type, or that is no upgrade. Both on from the start; their rows are under Your bags under Extras | junk mark, vendor mark, highlight (for a sell mark) |
| gray item | An item of poor quality, with a gray name: it sells for little. The button "Delete lowest value item" beside your bags deletes the bag slot of gray items worth least (DK, 2026-12-18); "Show the Delete lowest value item button" under Your bags under Extras shows it, on from the start | grey, junk (for a gray item), trash (for a gray item) |
| sound picker | The two controls for every sound choice (D-051, TICK-0233): a list of sounds, one per row, and a volume slider. A row's label names what the sound is for ("Interrupt sound"); player text rarely needs the words "sound picker" | sound dropdown, sound selector |
| volume | How loud a picked sound plays: 25%, 50%, 75% or 100%, on the sound picker's slider | loudness |
| voice sound | A spoken word that comes with HUDini, listed after the game's sounds as "Voice: Kick". "Voice lines" are the game's own error lines (D-028); "emote voices" are the sounds of player emotes (D-063) | callout |
| cursor ring | A see-through mark centered on the mouse cursor: a ring, a halo or four arrows (D-052). It grows stronger in combat, and stronger again in a group. Opt-in; its rows are under Cursor ring under Extras | mouse ring, cursor highlight |
| skull mark | The skull the game puts over a unit, the mark that tells a group what to hit first. "Skull mark on your target" sets it while you are the group leader, and /hud skull sets it once (TICK-0263). HUDini sets no other mark | skull icon, raid icon, raid marker, target marker |
| group leader | The player who leads your party or raid. The texts also say "lead the group" | party leader, raid leader |
| sound alert | A sound HUDini plays once when something happens: an alert shows, combat starts or ends, your health or mana drops low, an honorable kill. Most start off; the class file starts a few on. On the Alerts page: a class alert's sound is with its alert (saved for this class), the rest are under "Sound alerts" (every character); each row is "<what> sound" | audio alert, sound cue |
| class default | The spell the class file picks for your class; the first choice in each spell list, and its reset | auto, built-in (for class default) |
| class file | HUDini's list of spells for one class: its interrupt, dispels, purge, combat buffs and resource. A player rarely needs the word; prefer "HUDini knows no ... for your class" | class profile, profile |
| feed | The fading list of what you get (loot, money, XP, rep) | loot window, toast (for the feed) |
| highlight | A feed line that stands out because it matters | |
| idle | The state where the HUD hides because nothing needs your attention (short form: "nothing needs you") | smart, auto-hide |
| lock / unlock | Fix or free the HUD position | |
| hover | Show only while the pointer is over it ("Show bag buttons only on hover"). Older docs say mouseover; both are fine | |
| dispel / purge | Remove a harmful effect from a friend / a helpful effect from an enemy | cleanse (for both) |
| the game's own frames | The game's own frames: player, target, cast bar, XP bar, bag bar, menu buttons, minimap and windows. One of them is "the game's own experience bar". Their options page is **Game frames** | default frames, Blizzard frames, Blizzard (for the game's frames) |
| preset | A ready-made set of HUD settings, picked on the Whole HUD page (Minimal, Standard, Leveling). It was once called Style; code and older docs say style | profile, theme |
| Custom | The Preset dropdown's name for settings that match no preset | Manual, User |
| Your own text | The Health and power numbers choice that shows the text you write in Health text and Power text, with [percent], [current], [max] and [missing] replaced by their values (TICK-0265) | Custom (for this choice; the Preset dropdown uses Custom), custom text, format (for this text) |
| Health text | The options box for your own text on your health bar and your target's | health format, health string |
| Power text | The options box for your own text on your power bar and your target's | power format, power string |
| Edag | The author: "Made by Edag". With Khadgar, one of the two names in HUDini's text | |
| Khadgar | HUDini's host: he introduces himself on page 1 of setup at every flair level, and speaks in setup, the About window and the docs at Full. The only game character HUDini names | |
| AI help | How HUDini says that AI models helped make it: in the About window, the README and the store page, with no name of a model or company (D-032) | |
| About window | The small window with HUDini's version, who made it, and where to get help. Its credits and licenses section is "Credits and licenses" | about dialog, about box, info |
| setup | The few steps on first login that say what HUDini is and set up the HUD ("HUDini setup"; `/hud setup` or Extras > About > Run setup runs it again). It replaced the welcome card. "wizard" appears only in Khadgar's jokes | wizard (for setup, outside Khadgar's jokes), welcome card, welcome screen, intro, tutorial |
| More | The folded last part of an options page, for rows most players set once or never: "More (6)". The code calls it Advanced | Expert |
| plate | Your half or your target's half of the HUD's top: name, health, power and small icons in one frame. Player text says "your plate" and "the target's plate" | panel (for a plate), unit frame (for HUDini's own) |
| pet buttons | HUDini's row of your pet's actions under the experience bar. The game's own is "the game's pet buttons" | pet bar (for HUDini's) |
| Put this page back | The button that resets one options page, after it asks once | Defaults (for the button) |
| Move your HUD | The options button that frees the HUD, the feed and the timer bars; Done locks them | |
| Unlink the frames | The switch that lets your frame, the target's and its target's each have a place and a scale of their own. Off, they are "linked" | detach |
| minimap button | The HUDini button on the minimap edge: left-click opens the options, right-click runs HUDini setup | minimap icon, LDB icon, broker |
| flair | How much of the voice's touch HUDini's words have. One setting, three levels: Light (the default), Modest, Full ("Flair levels" below). Its option is "Guide's flair"; "personality" is fine in its tooltip | tone, verbosity, Plain (for level 0) |
| addons button on the minimap | The game's button on the minimap that lists your addons; HUDini has an entry there. Docs and tickets call it the AddOns menu; player text says where it is, because the Esc menu and Options also have an "AddOns" | AddOns menu (in player text), addon compartment, compartment |

## Style

- US spelling (color, center, armor).
- No names. HUDini's text names no person, company, product or trademark. Two names are allowed: the author, Edag, and the host, Khadgar. The About window adds two more: the legal line, "not affiliated with or endorsed by Blizzard Entertainment", and the font credit, "The Mozilla Foundation and Telefonica S.A." and "The Fira Code Project Authors". It also has the voice credit, which `about.shares` ends with: "Voice alert sounds: Edag, made with ElevenLabs (elevenlabs.io)." DK asked for it (D-050, correction): it is DK's own exception to D-032 for that one line, so a copy pass keeps it. The sound menu names "Voice: Kick" and "Voice: Shield" keep their words because the clips say them; exact entries in `tools/glossary_check.py` (EXACT) allow those two names and nothing else. At Full, lore place names (Dalaran, Azeroth) may appear in Khadgar's lines; at Light, only "Khadgar, of Dalaran" on page 1. Say "the game's own ..." for the game's frames and windows. The README's AI-help section and Credits, and the store page's AI-help paragraph, keep naming the AI model; the gate allows those names only there.
- Option labels: sentence case, no period ("Hide when idle").
- Tooltips: 1-2 sentences, the effect first ("Hides the HUD when nothing needs you. Shows it again in a fight.").
- Chat lines, four kinds, all through one `ns.Say`:
  - A setting changes: `HUDini: <Option label>: on.` (or `off.`, or the value). The label is the one in the options panel.
  - An answer: `HUDini: <sentence>.` ("HUDini: The HUD shows because you are in combat.")
  - An error: `HUDini: <what is wrong>. <what to do>.` ("HUDini: The feed is off. Type /hud feed to turn it on.")
  - Debug (`/hud debug ...`): `HUDini: <title>`, then indented lines. Debug words follow the glossary too.
- A sentence starts with a capital letter and ends with a period.
- One voice: the one in "Voice" below.

### Voice

**The texts in `Locales/enUS.lua` win.** Edag wrote every player text there. Where a rule below and those texts differ, the texts are right, and new text follows their voice. The rules below cover what the texts do not show.

Succinct, with a slight hint of flair: a learned mage who does his very best to sound like a normal person. He keeps it plain on purpose, and now and then the learning shows.

**What it is**

- Plain first. Each line works with the flair taken out. The flair never carries the meaning.
- One touch at most in a line, and most lines get none: about one line in five. This is level 0, Light, the default; levels 1 and 2 add more ("Flair levels" below).
- A small touch: a precise word where the plain one is flat ("settle", "call back", "vanish"); never a word that is also a game action, like "summon", a dry understatement, a calm and slightly formal turn ("as" for "because", "at once" for "right away").
- Calm and kind. The player did nothing wrong. Say what happened and what to do.

**What it is not**

- Not lore at Light: no quotes, places or in-jokes, except that page 1 of setup introduces Khadgar. At Modest and Full, Khadgar may use a lore place name, but never quotes the game and never needs lore to make sense.
- No contractions at Light ("it is", not "it's"); the one exception is the tagline, which matches the store page. Modest and Full may use them: Khadgar talks.
- Not theater: no "behold", "alas", "thee", no exclamation marks. The one exception is the feed's level-up highlight, `Level <n>!`: a big moment earns one.
- Not puns, memes, emoji, or a joke at the player's cost.
- Not longer. At level 0, a touch that adds more than about three words is cut.

**Where a touch may go**

| Surface | Flair |
|---|---|
| Option labels, section headers, buttons | None. Sentence case, the glossary word |
| A setting changes (`HUDini: <Option label>: on.`) | None. The format is fixed |
| Alerts on the HUD ("No bait") | None. They are read at a glance, in a fight |
| Errors | None in the "what to do" part. The "what is wrong" part stays plain too |
| Setup | The body lines follow the flair level the player picks on page 1. Questions, choice names and the line under each, "(default)", buttons, "Changes:" lines and page 7's alert lines have one text at every level. One exception: the line under each step 1 check box follows the level |
| About window | Made by, the tagline, the help line and the last line follow the flair level, and so does the `/hud version` chat line. Title, version, host line, AI line, the two section headers, the credits and licenses, the fan project line, header, link line, link, copy line, "Copied." and Close have one text |
| Tooltips | The first sentence is the effect, plain. A second sentence may have one |
| Chat answers, `/hud why`, `/hud help` lines | One at most in a line |
| Debug (`/hud debug ...`) | None. It is for bug reports |
| README, store page | One at most in a paragraph. Headings plain |

**Do and don't**

| Don't | Do | Why |
|---|---|---|
| Behold! Your HUD has vanished! | The HUD is hidden: nothing needs you. It returns the moment something does. | Theater and "!"; the touch is "the moment something does" |
| Oops, that spell eludes me. | There is no command called flarb. Type /hud help to see them all. | An error is plain: what is wrong, what to do |
| By the Kirin Tor, a mage HUD! | HUDini puts your action bars, health and target at the center of the screen. When nothing needs you, it vanishes. | No lore as a hook, no "!"; "vanishes" is the touch, and the name earns it |
| Drag it anywhere; the HUD will not mind. | Drag the blue box to where you want the HUD, then click Lock. | A how-to line in setup has one text, at every level |
| Lock the HUD: engaged. | Lock the HUD: on. | The setting format is fixed |

### Flair levels

One option, **Guide's flair** (Options > HUDini, under Advanced), and the first question in setup. Every rule above holds at every level, except where this table says more.

| Level | Name | In a line that may have flair |
|---|---|---|
| 0 | Light (default) | The voice above: one touch at most, in about one line in five, adding about three words at most |
| 1 | Modest | One touch in most such lines, sometimes two. A line grows by a few words at most |
| 2 | Full | A learned, formal turn in every such line, up to about 8 more words. In setup and the About window, the voice goes further: a warm, chatty old mage who rambles a little. He may speak as "I", and a text may end with one short aside or a small joke at his own cost. Still no lore, no theater words, no puns, no "!" |

**Full in setup and the About window.** The facts and the how-to words come first, as at every level; the aside comes last and carries no fact. One aside in a text at most. The joke is on the old mage, never on the player or the game. He is Khadgar. He names no one but himself and Edag, and he says "setup", not "wizard", except in his page 1 joke. A page must still fit the window. Samples:

- "Something about running setup seemed a little insulting to an old mage, until I really got into it."
- "Watch the HUD below: it changes size as you click, so you can judge it by eye. Take your time. I once spent a week choosing a hat."
- "Should it ever seem to have a mind of its own, simply ask it: type /hud why. It answers in one short line, a skill I never quite learned."

- **The same at every level:** labels, headers, buttons, setting lines, errors, alerts on the HUD, the feed and debug. They have one text. No level names a person, company or product; Khadgar and Edag are the only names.
- **Which lines may have flair:** the rows of "Where a touch may go" that allow one: chat answers, `/hud why` and `/hud help` lines, tooltips (each level words the same facts its own way, and the aside comes last), setup body lines, the About window's body lines, README and store page (one text: the docs are in Khadgar's voice where they say so).
- **Plain first, at every level.** Each line still works with the flair taken out, and the meaning comes first in the line.
- **A missing level uses the level below it**: a key with no text at a level shows the text of the level below. The texts of every level are in `Locales/enUS.lua`.
