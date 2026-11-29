# AutoArena

The other team in an arena, found before the gates open and followed all match,
for OctoWoW (WoW 1.12.1). It was the arena part of AutoBG and has its own addon now.

## What it does

- **Finds the other team.** Every way the game names a player is watched from the
  loading screen: nameplates already up, every combat and aura event, totems and
  pets that lead to their owner (named at once, even while he stays out of sight),
  your team's targets, UnitXP's enemy cycle and the game's own Tab. A name the
  scoreboard gives is matched to the player the moment he comes into view, and
  the slots follow your group as it fills. The last team you met is watched for:
  one of them coming into view fills his row at once. Nothing is guessed: a slot
  stays "?" until the game shows who is there. Until the team is found your
  nameplate range is at its widest, 80 yards (nameplates see through the gates),
  and back to your own setting after. The
  arena scoreboard and the server's team list name the whole team (class and race)
  the moment the gates open. A slot shows "?" until its enemy is found; after the
  match nobody new is added.
- **One row per enemy**, in the order found, so a row never moves under a click:
  class-coloured health, mana/rage/energy, cast bar (orange cast, blue channel, grey
  uninterruptible), PvP trinket and racial with their cooldowns, raid icon, gold
  border on your target and blue on your focus, how many of your group target him,
  distance with line of sight. Left click targets, right click focuses,
  Shift-click tells your team his name and class in battleground chat.
- **Who he targets:** "> YOU" in red on his row, or your teammate's name; the
  title counts how many target you.
- **Crowd control on his row:** the stun, fear, polymorph, silence or root he is
  under (or his Divine Shield or Ice Block), with the seconds left.
- **Diminishing returns:** small icons right of his row show how long his next
  one of a kind lasts (½, ¼, IMM) until the window closes. OctoWoW publishes no
  rules, so AutoArena measures every crowd control in your matches and shows a
  kind only once the measures have proven its rule; until then, nothing.
- **His cooldowns** (15 s or longer, and every interrupt) with the time left,
  left of his trinket; his cast bar covers them while he casts. All spell data
  comes from the game itself, so OctoWoW's changes are always in.
- **Stealth tracker.** A Stealth, Vanish or Prowl, heard as a cast, an aura or a
  combat event, shows on the row (the spell's icon, how long ago, how far his last
  spot is). While you see a hidden enemy, at any distance or behind a wall, a
  card stands on screen with his distance, and goes when you no longer see him;
  a sound when he comes into sight, a click targets him. Rogues can switch on
  Sap on click: the click casts Sap on him.
  A hidden enemy's spell on one of you (a Sap, an opener) raises its own card.
- **Out of view:** an enemy you cannot see keeps his last health and how long ago.
- **Enemy pets** in a list of their own; an alert when an enemy drinks (once he
  can be attacked); optional callouts to your team at 25% and at death.
- **A match log** (`AutoArenaDB.arenaLog` in the saved file) records what each
  source answered and when, for the last 8 matches.

## DLLs it calls

ClassicAPI (GUID events, unit tokens by name, the name cache, auras and their
timing, spell mechanics, Tab targeting, settings window), NamPower (spell data:
cooldowns and effect mechanics; `SPELL_GO_OTHER`, `BUFF_ADDED_OTHER`,
`AURA_CAST_ON_OTHER` and the others),
UnitXP (the enemy cycle, line of sight), SuperWoW (the nameplate range).

## Install

Unzip the release into `Interface\AddOns` so that
`Interface\AddOns\AutoArena\AutoArena.toc` exists, and restart the game.
`/aa` opens the settings (also under AddOn Options); *Preview* shows the frame to drag. In an arena,
drag the enemy frame itself (out of combat).

The crossed swords on the minimap: **click** to switch the enemy frame, the preview, the warning sounds and the callouts; **right-click** for the settings; **drag** to move it. The settings can hide it.

Key Bindings > AutoArena: a key to target or focus enemy 1 to 5.

`/aa sap` casts Sap on the enemy on the stealth card, your target kept. A macro
with `/aa sap` and `/abg sap` (AutoBG) on one key works everywhere.
