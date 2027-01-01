> Delete this file once every section below is done (or moved elsewhere) and reviewed. Mark finished sections [done]; don't remove them.

# Settings window and alert upgrades (0.6.0)

## Context

- **Goal**: players can choose which warnings they see and how they sound, from a small window, and get a low ammo warning. This came from a polish review of 0.5.2, which found that settings are slash-only, no warning can be turned off, and alerts can't be tried outside a real situation.
- **Done when**: 0.6.0 has five warning switches, a sound choice, `/eht test`, a settings window on bare `/eht`, and a low ammo warning (or ammo was dropped under step 1). The live checks in step 7 pass, including an upgrade from 0.5.2.
- **Out of scope**: new or changed macros, the game's own AddOns options page, a minimap button, localization, automatic feeding or ammo buying, a test suite.
- **Today**: repo `/home/joshe/EspiHunterTools`, World of Warcraft: Forever 1.60.1 (Interface 16001). `EspiHunterTools.lua` holds alerts, slash commands and the support panel. `Macros.lua` holds macros and shares helpers through `ns`. `docs/SPEC.md` is the behavior spec. There is no test suite, and per `CLAUDE.md` none should be suggested.
- **Decisions**:
  - One release, 0.6.0, so there is one round of live checks. Rejected: several small releases.
  - Five switches, all on by default: missing or dead pet, yellow happiness, red happiness, Cheetah, ammo. Rejected: one happiness switch, because yellow could not be silenced alone.
  - Bare `/eht` opens settings, and `/eht help` prints the command list. Existing commands keep working.
  - The window uses the existing `CreatePanel` style, not the game's options page, which may not exist in this client.
  - Ammo warns below 200 by default, adjustable, on by default. Low ammo shows out of combat only; zero ammo also shows in combat.
  - At most two warnings show, in the order pet, Cheetah, ammo. The panel does not grow.
  - `reset` restores every setting, but not `macrosOffered`.
- **Assumptions** (not confirmed with the user or in the client):
  - `/eht test` lasts 5 seconds and follows the sound setting. If sound is off, it says so in chat.
  - The sound choices are three or four built-in game sounds, with the raid warning as default. Sound stays off by default.
  - The ammo level can be set from 50 to 2000.
  - Nothing here has been checked in the live client.
- **Risks** (from the pre-mortem):
  - Ammo is misread: step 1 tests it first, with a clear rule for dropping it.
  - The ammo warning nags: its sound plays once per shortage, and one click turns it off.
  - An update breaks alerts: the window lives in its own file, saved values are checked on load, and step 7 tests the upgrade.

## 1. Check client support in game

- **Who**: user. Claude must not attempt this; it needs the live client. Claude can supply the commands below.
- **Why**: ammo is the riskiest unknown, so its result decides whether step 5 happens.
- **Where**: live Forever client, on a Hunter with a ranged weapon.
- **Proposed approach**: type each line in chat and note the result.
  1. With ammo equipped: `/dump GetInventoryItemID("player", 0), GetInventoryItemCount("player", 0)`. Compare the count with the character sheet.
  2. Repeat in combat, in an instance, and with the ammo slot empty. Some older clients report a count of 1 for an empty slot, so the item ID matters.
  3. Repeat after firing a few shots, to confirm the count drops.
  4. `/dump issecretvalue and issecretvalue(GetInventoryItemCount("player", 0))` in combat.
  5. `/dump SOUNDKIT.RAID_WARNING, SOUNDKIT.READY_CHECK, SOUNDKIT.ALARM_CLOCK_WARNING_3, SOUNDKIT.IG_QUEST_LOG_OPEN`. Any that print a number can be offered as a choice.
  6. `/dump pcall(GetInventorySlotInfo, "AmmoSlot")`. It must print `true, 0`. The addon turns the ammo warning off if this fails.
- **Status**: step 5 was built before these checks, at the user's request. If they fail, remove the ammo code, settings and docs before release.
- **Rule**: if the out-of-combat count is wrong or unreadable, mark step 5 `[done] (dropped)` and leave out the ammo switch, level and saved keys. If only the in-combat value is unreadable, keep ammo but show nothing in combat.
- **Depends on**: nothing. Steps 2 to 4 can proceed while waiting.
- **Door**: two-way. **Undo**: nothing changes.
- **Verify**: results are written into this section.
- **Risks / open questions**: ammo may not exist as an equipped slot in this client.
- **Suggested scope**: checks only.

## [done] 2. Settings storage and warning switches

- **Who**: Claude.
- **Why**: the window, sounds and ammo all need saved settings that are safe to load.
- **Where**: `EspiHunterTools.lua`: `defaults`, `eventHandlers.ADDON_LOADED`, `GetPetWarning`, `Refresh`, `ShowWarnings`, the `reset` command.
- **Proposed approach**:
  - Add flat keys to `defaults`: `warnPet`, `warnContent`, `warnUnhappy`, `warnCheetah` (all `true`) and `soundChoice` (`"raid"`). Keep `sound` as the existing on/off boolean. Step 5 adds the ammo keys.
  - On load, replace any value of the wrong type or out of range with its default. This includes `scale` (0.5 to 2) and a malformed `point`. Leave unknown keys alone.
  - Filter by switch after a warning is worked out. `TrackCheetah` must still run when the Cheetah switch is off, so its state stays current.
  - Make `reset` loop over the defaults, skipping `macrosOffered`.
  - Put setting changes behind one function that saves, applies and refreshes. Expose it and a getter on `ns`. Do not expose `db` directly at file load, because `ADDON_LOADED` replaces it.
- **Depends on**: nothing.
- **Door**: one-way once released, because it adds saved keys. **Hits**: every player's `EspiHunterToolsDB`. **Worst case**: a setting is misread and a warning stays silent. **Way back**: 0.5.2 ignores unknown keys, so downgrading is safe. **Made safer by**: only adding keys, never renaming or retyping existing ones.
- **Verify**: with each switch off, only that warning disappears. Hand-edit `scale = "x"` into the saved file while logged out, log in, and confirm alerts work at scale 1.
- **Undo**: `git revert`. Before live testing, copy `EspiHunterToolsDB`'s saved file.
- **Risks / open questions**: none open.
- **Suggested scope**: storage, filtering and reset. No window yet.

## [done] 3. Test command and sound choices

- **Who**: Claude.
- **Why**: players can't see or hear an alert without a real problem, and there is only one sound.
- **Where**: `EspiHunterTools.lua`: `PlayAlertSound`, `Refresh`, `HidePanel`, the slash command handler.
- **Proposed approach**:
  - Add a small ordered sound list (key, label, `SOUNDKIT` name). Skip entries this client lacks, and fall back to the raid warning if the saved choice is missing.
  - Keep `sound on|off`, and add `sound <key>`, which selects that sound and turns sound on.
  - `/eht test` shows the dead-pet and Cheetah samples for 5 seconds, ignoring the switches, then returns to normal through `QueueRefresh`. It overrides the unlock preview while it runs. Entering combat ends it at once.
  - Clear the remembered on-screen warnings when a test ends, so a real warning that follows still plays its sound.
- **Depends on**: step 2, and step 1.5 for the final sound list.
- **Door**: two-way. **Undo**: `git revert`.
- **Verify**: `/eht test` shows two lines, plays the chosen sound if on, and clears after 5 seconds. Starting a fight during a test shows only real warnings.
- **Risks / open questions**: a repeated `/eht test` must not let the first timer cut the second short.
- **Suggested scope**: built-in sounds only, no sound files.

## [done] 4. Settings window

- **Who**: Claude.
- **Why**: slash-only settings are hard to discover.
- **Where**: new `Settings.lua`, added after `Macros.lua` in `EspiHunterTools.toc`; the slash command handler and `ns` exports in `EspiHunterTools.lua`; `ShowMacrosPanel` in `Macros.lua`, reached through `ns.HandleMacrosCommand("")`.
- **Proposed approach**:
  - Follow the `Macros.lua` pattern: return early unless `ns.enabled`, reuse `ns.CreatePanel`, and build the window on first open.
  - Contents: a checkbox per warning, sound on/off with a button that cycles and plays the choices, scale with minus and plus buttons (steps of 0.1), and buttons for Lock/Unlock, Test, Reset, Macros and Links.
  - Every control uses the step 2 function, and the window redraws when a slash command changes a setting.
  - Bare `/eht` opens the window. `/eht help` and unknown commands print the command list, updated with `help` and `test`.
  - If `Settings.lua` did not load, bare `/eht` prints the command list. Alerts must not depend on this file.
- **Depends on**: steps 2 and 3.
- **Door**: two-way. **Undo**: `git revert`.
- **Verify**: every control takes effect at once and survives `/reload`. Escape closes the window. Temporarily remove `Settings.lua` from the `.toc` and confirm alerts and slash commands still work.
- **Risks / open questions**: confirm `UICheckButtonTemplate` exists in this client. `BasicFrameTemplateWithInset` and `UIPanelButtonTemplate` are already in use.
- **Suggested scope**: one plain window. No tabs, profiles or minimap button.

## [done] 5. Low ammo warning

- **Who**: Claude.
- **Why**: running out of ammo is a common Hunter problem the addon does not cover.
- **Where**: `EspiHunterTools.lua`: `warnings`, `Refresh`, `ShowWarnings`, `defaults`, event registration; `Settings.lua` for the switch and level.
- **Proposed approach**:
  - Add `warnAmmo` (`true`) and `ammoLevel` (`200`) to `defaults`, and `/eht ammo <50-2000>`. Add the switch and minus/plus buttons (steps of 50) to the window.
  - Add `GetAmmoWarning(inCombat)`. Show "Low ammo" (yellow) when the count is above zero and below the level, out of combat only. Show "Out of ammo" (red) at zero, in or out of combat.
  - Give no warning when no ranged weapon is equipped, the weapon is thrown, or a value is missing or secret. Use `isSecret` before any comparison. Use the item ID to detect an empty slot, as found in step 1.
  - Change `ShowWarnings` to take the first two of pet, Cheetah and ammo.
  - Play the ammo sound once per shortage. Rearm it when the count returns to the level or above. Reaching zero may play once more.
  - Refresh on ammo and equipment changes. Register the new events under `pcall`, because registering an event the client lacks is an error.
- **Depends on**: steps 1, 2 and 4.
- **Door**: one-way once released, for the two new saved keys. The blast radius matches step 2.
- **Verify**: set the level just above the current count and confirm the warning shows, hides in combat and returns afterwards without a second sound. Unequip all ammo and confirm "Out of ammo" shows in combat. Unequip the bow and confirm nothing shows.
- **Undo**: `git revert`, or ship with `warnAmmo` defaulting to `false`.
- **Risks / open questions**: item data may not be ready just after login, so a missing value must mean no warning, not zero.
- **Suggested scope**: equipped ammo only, not spare stacks of other types.

## [done] 6. Docs and version

- **Who**: Claude edits. The user commits, tags and pushes.
- **Why**: the spec, README and changelog describe every command and saved key.
- **Where**: `docs/SPEC.md` (sections 2, 3, 4, 6, 7), `README.md` (features, commands, pre-upload checks), `CHANGELOG.md`, `EspiHunterTools.toc` (`Version` and `Notes`).
- **Proposed approach**: document the new behavior. Update spec section 7, which currently rules out tracking beyond pet and Cheetah. State in the changelog that bare `/eht` now opens a window and that the ammo warning is on by default.
- **Depends on**: steps 2 to 5.
- **Door**: two-way. **Undo**: `git revert`.
- **Verify**: every command in the slash handler appears in the README and spec, and the `.toc` says 0.6.0.
- **Risks / open questions**: none.
- **Suggested scope**: only what this release changes.

## 7. Live checks and release

- **Who**: user. Claude must not attempt this.
- **Why**: there is no test suite, so the live client is the only real check.
- **Where**: live Forever client, then git.
- **Proposed approach**:
  1. Back up the `EspiHunterTools.lua` saved file under the client's `WTF/Account/<account>/SavedVariables`.
  2. With 0.5.2 installed, set a custom position, scale and sound. Install the new build, restart the client, and confirm all three are kept and every warning is on.
  3. Run the Verify line of steps 2 to 5, then the existing checklist in `README.md`.
  4. Log in on a non-Hunter and confirm the addon prints nothing.
  5. Review with `/espi-review`, commit, then tag `0.6.0` and push the tag.
- **Depends on**: all earlier steps.
- **Door**: one-way. **Hits**: everyone who updates, because `.github/workflows/release.yml` uploads to CurseForge on a tag push. **Worst case**: alerts fail for all users, seen as Lua errors or Discord reports. **Way back**: publish a fixed 0.6.1; a downloaded release can't be recalled. **Safer route**: finish items 1 to 4 on a local copy before tagging.
- **Verify**: the GitHub Action passes and 0.6.0 appears on CurseForge.
- **Undo**: archive the file on CurseForge and publish a fix.
- **Risks / open questions**: none.
- **Suggested scope**: 0.6.0 only.
