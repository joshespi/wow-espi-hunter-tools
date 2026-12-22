# Espi Hunter Tools - Behavior Spec

Source of truth: `EspiHunterTools.lua`. Where this spec and the README disagree, the code wins (see Discrepancies). This spec covers every current feature, including `macros`.

## 1. Target and scope

- Client: World of Warcraft: Forever 1.60.1 (`## Interface: 16001`).
- Hunters only. For any other class the addon does nothing and prints nothing: no panel, no slash commands, no saved data written.
- The addon needs `C_PetInfo.GetPetHappiness`, `C_SpellBook.IsSpellKnown` and `C_SpellBook`. If any is missing, it prints one chat line at load ("this client is missing the pet or spellbook APIs the addon needs, so it is disabled.") and then does nothing else, including no slash commands.
- Chat output is prefixed `Espi Hunter Tools:` (colored).

### Restricted APIs

The client may withhold ("secret") values. The addon must never error or warn on a value it cannot read.

- `issecretvalue` is used on `UnitExists("pet")`, `UnitIsDead("pet")`, `GetPetHappiness()`, the aura lookup result, cast spell IDs, and localized spell names. If the function does not exist, nothing is treated as secret.
- Aura lookup (`C_UnitAuras.GetPlayerAuraBySpellID`) runs under `pcall`; an error is treated like a secret result.
- `C_Secrets.ShouldSpellAuraBeSecret(5118)` is consulted only when the aura lookup returns nothing readable-and-absent (see 2.3).
- Cast events (`UNIT_SPELLCAST_SUCCEEDED`) stay readable and are used to track aspect switches.

## 2. Warnings

Alerts show in one panel (380 wide, near top-center by default, `HIGH` strata, clamped to screen) with one or two lines of large text on a dark background. The panel is not clickable unless unlocked.

| Key | Text | Color |
|---|---|---|
| missing | No pet summoned | red |
| dead | Your pet is dead | red |
| content | Feed your pet - content (yellow) | yellow |
| unhappy | Feed your pet - unhappy (red) | orange |
| cheetah | Drop Aspect of the Cheetah | red |
| cheetahUnknown | Check Cheetah - buff data restricted | yellow |

### 2.1 Global suppression

No warning shows (panel hidden) while the player is dead or a ghost, on a taxi (flight path), or in a vehicle. Exception: while the panel is unlocked (see 3), the preview shows regardless.

### 2.2 Pet warnings (at most one)

Evaluated in and out of combat, in this order:

1. If pet existence or death is unreadable (secret): no pet warning.
2. Pet does not exist: `missing` only if in combat and Call Pet (spell 883) is known. Otherwise none.
3. Pet is dead: `dead` only in combat. Out of combat: none (revive freely); happiness is not checked.
4. Pet alive: happiness from `GetPetHappiness()`. Unreadable (secret): none. `1` (red) gives `unhappy`; `2` (yellow) gives `content`; any other value (green, none) gives no warning. Shown in and out of combat.

Clear: a pet warning clears when its condition stops holding (pet summoned/revived, fed to green, combat ends for combat-only ones, or global suppression applies).

### 2.3 Cheetah warnings (in combat only)

No Cheetah warning shows out of combat. Requires Aspect of the Cheetah (5118) known; otherwise none. If `C_UnitAuras.GetPlayerAuraBySpellID` does not exist: none.

In combat:

- Aura lookup readable and present: `cheetah`.
- Lookup errored or returned a secret value: `cheetahUnknown`, unless Cheetah is recorded as off (below), then none.
- Lookup readable and absent: none if `ShouldSpellAuraBeSecret(5118)` is false (Cheetah is off). If it is true, the absence may just mean the aura is hidden: `cheetahUnknown` unless Cheetah is recorded as off.

Off record: an in-memory flag (not saved), unset at load. It is set from every readable aura result, in or out of combat: present clears it, absent sets it (in combat, only when the absence is trusted per the rule above). Out of combat every refresh reads the aura, so the player enters combat with an accurate record. Casts also update it, since they stay readable when auras do not: a successful player cast of Aspect of the Cheetah clears it; a successful cast of any listed other aspect sets it. Listed spell IDs: Beast 13161, Monkey 13163, Pack 13159, Hawk 13165 14318 14319 14320 14321 14322 25296 27044, Wild 20043 20190 27045, Viper 34074. A secret cast spell ID is ignored. Only a recognized cast queues a refresh from that event.

Known limit: dropping Cheetah in combat without a cast (for example `/cancelaura`, as in the README macro, or right-clicking the buff) does not update the record. If aura data is restricted at that point, `cheetahUnknown` stays up until another aspect is cast or combat ends.

The addon never removes Cheetah itself; that needs a player action.

### 2.4 Combining and priority

- Pet warning is line 1; Cheetah warning is line 2. This order is required.
- Only one warning: it uses line 1 and the panel is one line tall (34). Two warnings: panel is two lines tall (58). A lone Cheetah warning is on line 1.
- Pet warning alone out of combat is possible (content/unhappy); Cheetah then never appears.

### 2.5 Presentation, fade, sound

- When the panel goes from hidden to shown it fades in over 0.15 s.
- Sound (`SOUNDKIT.RAID_WARNING`) plays only if `db.sound` is true, and only when the panel appears or the combination of warnings changes (the first/second keys). Re-evaluating the same combination does not replay. Hiding the panel forgets the combination, so a returning warning alerts again.

### 2.6 Refresh triggers

Refresh is queued, and coalesced to at most one per rendered frame, on: `PLAYER_ENTERING_WORLD`, `PLAYER_REGEN_DISABLED/ENABLED`, `PLAYER_DEAD/ALIVE/UNGHOST`, `PLAYER_CONTROL_LOST/GAINED`, `SPELLS_CHANGED`, `UNIT_PET` (player), `UNIT_HEALTH` (pet), `UNIT_HAPPINESS` (pet), `UNIT_AURA` (player), `UNIT_ENTERED_VEHICLE`/`UNIT_EXITED_VEHICLE` (player), and recognized aspect casts. There is no polling.

## 3. Panel position, scale, lock

- Default position: anchor `TOP` of `UIParent` at `CENTER`, offset (0, 148). Default scale 1.
- Locked (default on every load; lock state is not saved): mouse disabled, normal warnings.
- Unlocked: panel shows a preview line ("Espi Hunter Tools - drag to move", yellow) on one line, overriding all warnings and suppression. Left-drag moves it; on drag stop the position is saved.
- Locking returns to normal evaluation.

## 4. Slash commands

`/espihunter` and `/eht` are equivalent. Input is lowercased and trimmed; the first word is the command and the rest is the argument. Messages below are shown with the chat prefix.

| Command | Behavior | Output |
|---|---|---|
| `unlock` | Unlock panel, show preview | `unlocked. Drag the alert, then type /espihunter lock.` |
| `lock` | Lock panel | `locked.` (also when already locked) |
| `scale <n>` | If `n` converts to a number with 0.5 <= n <= 2 (inclusive), apply immediately and save | `scale set to <n>.` |
| `scale` invalid/missing/out of range | Nothing changes | `usage: /espihunter scale 0.5-2` |
| `sound on` / `sound off` | Set and save `db.sound` | `sound on.` / `sound off.` |
| `sound` with anything else | Nothing changes | `usage: /espihunter sound on\|off` |
| `reset` | Position, scale and sound back to defaults (position to default anchor, 1, false), applied now. Lock state unchanged. | `position, scale and sound reset.` |
| `links` | Open the support panel (4.1) | none |
| `macros ...` | See section 5 | |
| empty or unknown | Nothing changes | `commands: unlock, lock, scale <0.5-2>, sound on\|off, reset, links, macros` |

### 4.1 Support links panel

A closable (Escape, X) dialog titled "Espi Hunter Tools Support", centered, with the instruction "Click a field and press Ctrl+C (Cmd+C on Mac) to copy." Canonical links, in this order, each in a read-only selectable box (focus selects all; typing reverts the text):

1. Discord: `https://discord.gg/6QXzmaSjW`
2. Venmo: `https://venmo.com/u/Josh-Espinoza-18`
3. GitHub Sponsors: `https://github.com/sponsors/joshespi`
4. Bitcoin (BTC) address: `bc1q3742790fs0xe93nlcj3e4ta5m0fenykkt5euqq`

The `.toc` carries `X-Discord` (Discord) and `X-Donate` (Venmo, the primary donation link). This list is the canonical set; README matches it.

## 5. Macros (`/espihunter macros`)

Creates ready-made macros from a built-in catalog. Saves one flag, `macrosOffered` (5.5). Needs the client macro API (`GetMacroIndexByName`, `GetMacroInfo`, `GetNumMacros`, `CreateMacro`, `EditMacro`); if any is missing, every `macros` form prints `this client is missing the macro APIs this feature needs, so /espihunter macros is disabled.` and does nothing else.

### 5.1 Commands

- `macros`: open the macros panel (5.4).
- `macros list`: one chat line per catalog entry: `<key> - <name>: <desc> (<status>)`. Status is `unavailable` (entry fails validation), `learn <Spell> first.` (spell not known), `installed`, `differs from ours, create to update`, or `not created`. Works in combat.
- `macros create <key>`: install or update that entry (5.3). Unknown key: `no macro named '<key>'. Type /espihunter macros list.` (keys are matched lowercase).
- Anything else, including `create` with no key: `usage: /espihunter macros [list | create <key>]`.

### 5.2 Catalog and name ownership

Catalog, five entries (one line per `/` below):

| Key | Name | Description | Body | Spells (`{spellN}`) |
|---|---|---|---|---|
| mark | `EHT Mark` | Send pet and cast Hunter's Mark | `#showtooltip {spell1}` / `/petattack` / `/cast {spell1}` | 1: Hunter's Mark (1130, 14323, 14324, 14325) |
| aspect | `EHT Aspect` | Hawk in combat, Cheetah out of combat | `#showtooltip` / `/cast [combat] !{spell1}` / `/cast [nocombat] !{spell2}` | 1: Aspect of the Hawk (13165, 14318, 14319, 14320, 14321, 14322, 25296); 2: Aspect of the Cheetah (5118) |
| trap | `EHT Trap` | Set pet passive and cast Freezing Trap | `#showtooltip {spell1}` / `/petpassive` / `/cast {spell1}` | 1: Freezing Trap (1499, 14310, 14311) |
| pet | `EHT Pet` | Pet attacks; hold Shift to call it back | `/petattack [nomod:shift]` / `/petfollow [mod:shift]` | 1: Call Pet (883), required but not cast |
| mend | `EHT Mend` | Revive Pet if dead or missing, otherwise Mend Pet | `#showtooltip` / `/cast [@pet,dead][nopet] {spell2}; {spell1}` | 1: Mend Pet (136, 3111, 3661, 3662, 13542, 13543, 13544); 2: Revive Pet (982) |

- Each entry lists its spells. `{spellN}` is replaced with the client's localized name of spell N's first listed ID; if the name is unavailable, empty or secret, the English name in the table is used.
- A spell counts as known if any of its listed IDs (ranks) is known. An entry is `unlearned` until every listed spell is known; the message names the first unknown spell. So `EHT Aspect` stays `unlearned` from level 10 to 19, while the player has Hawk but not yet Cheetah.
- `EHT Trap` leaves the pet on passive; the player sets it back by hand.
- `EHT Pet` casts no spell. It lists Call Pet only so that it stays `unlearned`, and does not trigger the first-load offer (5.5), until the player can have a pet. It shows the default question-mark icon.
- `EHT Mend` stays `unlearned` until both Mend Pet and Revive Pet are known. With no pet out it casts Revive Pet, because a dead pet whose corpse is gone may no longer be reported as a pet. If the pet is only dismissed, that cast fails.
- Ownership rule: the addon only creates, reads or edits macros whose name exactly matches a catalog entry, and every catalog name must start with `EHT ` and be at most 16 characters. Macro names are a public contract: renaming one orphans players' existing copies, so names must not change after release.
- Validation: a catalog entry whose name breaks the prefix/length rule, whose body has a `{spellN}` with no matching spell (or a bare `{spell}`), or whose built body exceeds 255 characters, is `unavailable`; the problem is printed in chat once at load and again when the entry is used. This is a developer safeguard; shipped entries must pass.
- Lookup is by exact name through the client, which searches both macro tabs. Created macros go to the character tab.

### 5.3 Install / update rules

`macros create <key>` and the panel button run the same checks in this order, stopping at the first failure:

1. Macro API missing: message above.
2. In combat: `macros can't be created or changed in combat. Try again after the fight.`
3. Entry invalid: the problem message (5.2).
4. Spell not known: `learn <Spell> first.`
5. State by comparing the existing macro body to ours (trailing whitespace ignored):
   - Installed: `macro '<name>' is already installed.`
   - Changed (exists, body differs): a confirmation dialog asks `Replace the text of your '<name>' macro with the Espi Hunter Tools version? Your edits to it will be lost.` (Yes/No). Nothing changes unless the player accepts; on Yes the checks above run again. The player's icon is kept, only the text is replaced. Result: `updated macro '<name>'.` or `could not update macro '<name>'.`
   - Missing: if the character tab is full (character count >= 18, or `MAX_CHARACTER_MACROS`), print `your character-specific macro tab is full (18/18). Delete one in /macro, then try again.` and create nothing. Otherwise create it per-character with the catalog icon. Success: `created macro '<name>'. Drag it from the macro window (/macro) to your action bar.` and the new macro is picked up onto the cursor. Failure: `could not create macro '<name>'.`

Macros are never deleted by the addon. General (account-wide) macros are never created.

### 5.4 Panel

Dialog "Espi Hunter Tools Macros", centered, closable with Escape. One row per catalog entry: name, description, macro text preview, and a button:

- Normal: gold name, white description; button `Create` (missing), `Update` (changed) or `Installed` (disabled).
- Entry invalid or spell unknown: grey name, grey description (`Unavailable: <problem>` or `Learn <Spell> first.`), button `Create` disabled.

The panel refreshes when opened, after each install attempt, and on `UPDATE_MACROS` and `SPELLS_CHANGED` while open. The buttons are not disabled in combat; clicking refuses with the combat message.

### 5.5 First-load offer

On each `PLAYER_ENTERING_WORLD`, if `db.macrosOffered` is false, the macro API exists, the player is not in combat, and at least one catalog entry is `missing` (valid, spell known, not yet created), the addon shows a Yes/No dialog and, only if the dialog opened, sets `db.macrosOffered = true`. The dialog reads `Espi Hunter Tools can create ready-made macros for you. Open the macros window now?` followed by `You can open it any time with /eht macros.` Yes opens the panel (5.4); No or Escape just closes it. Otherwise nothing happens and the flag stays false, so the offer waits until a later loading screen (for example after Hunter's Mark is learned). The offer is shown at most once per account; `reset` does not clear it.

## 6. Saved data

`SavedVariables: EspiHunterToolsDB` (account-wide, plain table). Because this is a stored format, changes to it are one-way doors: shipped versions can write it, and older or newer versions must still read it. Do not rename or retype keys without a migration.

| Key | Type | Default | Notes |
|---|---|---|---|
| `scale` | number | `1` | Set only by `scale` (validated 0.5-2) or `reset`. |
| `sound` | boolean | `false` | Set by `sound` or `reset`. |
| `point` | `{ point, "UIParent", relativePoint, x, y }` or `nil` | `nil` | Written on drag stop; `nil` means the default anchor. Element 2 is always `"UIParent"`; only elements 1, 3, 4, 5 are used. |
| `macrosOffered` | boolean | `false` | Set to `true` once the first-load macros offer (5.5) has opened. Not touched by `reset`. |

- On load, missing keys are filled from defaults; unknown keys are left alone. Loaded values are not re-validated, but `scale` falls back to 1 if falsy.
- No version field exists. The lock state and the Cheetah switch-off record are not saved. The macros feature saves only `macrosOffered`.

## 7. Out of scope

- Non-Hunter classes (silent no-op).
- Dropping Aspect of the Cheetah automatically (needs a player action; the README documents a player-made macro instead).
- Feeding, summoning or reviving the pet automatically (`EHT Mend` revives only when the player presses it).
- Warnings for other aspects or buffs; any tracking beyond pet state and Cheetah.
- Macro deletion, general (account-wide) macros, macros outside the `EHT ` prefix.
- Localization of addon messages (only the macro spell name is localized).

## Discrepancies (code vs README/docs)

- README "Before uploading" names `EspiHunterTools-0.1.0.zip`; the `.toc` version is 0.2.2.
- README says the happiness reminder clears when the game reports green. The code clears it for any value other than red/yellow, including an unreadable one.
- README does not state that a dead pet gives no warning out of combat, or that Cheetah is checked only in combat (the first is implied by "In combat"; the second is only implied).
- The `.toc` Notes line does not mention the support panel or macros; README and CHANGELOG do cover macros.
- README says `links` shows "Discord and donation links"; Discord is a support link and the other three are donation options (BTC is an address, not a link).
