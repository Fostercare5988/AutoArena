# AutoArena

The other team in an arena, found before the gates open and followed all match,
for OctoWoW (WoW 1.12.1). It was the arena part of AutoBG and has its own addon now.

## What it does

- **Finds the other team.** Every way the game names a player is watched from the
  loading screen: nameplates already up, every combat and aura event, totems and
  pets that lead to their owner (named at once, even while he stays out of sight),
  your team's targets, UnitXP's enemy cycle. Until the team is found your
  nameplate range is at its widest, 80 yards (nameplates see through the gates),
  and back to your own setting after. The
  arena scoreboard and the server's team list name the whole team (class and race)
  the moment the gates open. A slot shows "?" until its enemy is found; after the
  match nobody new is added.
- **One row per enemy**, in the order found, so a row never moves under a click:
  class-coloured health, mana/rage/energy, cast bar (orange cast, blue channel, grey
  uninterruptible), PvP trinket and racial with their cooldowns, raid icon, gold
  border on your target and blue on your focus, how many of your group target him,
  distance with line of sight. Left click targets, right click focuses.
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

ClassicAPI (GUID events, unit tokens by name, the name cache, auras, settings window), NamPower
(`SPELL_GO_OTHER`, `BUFF_ADDED_OTHER`, `AURA_CAST_ON_OTHER` and the others),
UnitXP (the enemy cycle, line of sight), SuperWoW (the nameplate range).

## Install

Unzip the release into `Interface\AddOns` so that
`Interface\AddOns\AutoArena\AutoArena.toc` exists, and restart the game.
`/aa` opens the settings (also under AddOn Options); *Preview* shows the frame to drag.

The crossed swords on the minimap: **click** to switch the enemy frame, the preview, the warning sounds and the callouts; **right-click** for the settings; **drag** to move it. The settings can hide it.

`/aa sap` casts Sap on the enemy on the stealth card, your target kept. A macro
with `/aa sap` and `/abg sap` (AutoBG) on one key works everywhere.
