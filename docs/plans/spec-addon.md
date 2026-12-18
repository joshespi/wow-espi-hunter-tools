> Delete this file once every section below is done (or moved elsewhere). Remove a section as soon as it's completed.

# Spec plan: Espi Hunter Tools

## Write the addon's spec

**Why:** The repo has no spec, so reviews cannot check changes against intended behavior. README and CHANGELOG describe features informally, but nothing states edge cases or what is out of scope.

**Where:** New file, suggested `docs/SPEC.md`. Code lives in `EspiHunterTools.lua`; metadata in `EspiHunterTools.toc`.

**What the code does today (as far as it shows):**
- Loads only for Hunters (`UnitClass` check at the top of `EspiHunterTools.lua`).
- Alert panel warnings: pet dead or missing (in combat, after Call Pet is learned), pet happiness yellow/red (in and out of combat), Aspect of the Cheetah active in combat (with a fallback message when aura data is restricted).
- Alerts hidden while dead, on a flight path, or in a vehicle. Events coalesced into one refresh per frame.
- Saved variables `EspiHunterToolsDB`: position, scale, sound.
- Slash commands `/espihunter` and `/eht`: `unlock`, `lock`, `scale <0.5-2>`, `sound on|off`, `reset`, `links` (copyable Discord/donation panel).
- Prints a message when the client lacks needed APIs.

**What the spec should cover:**
- Each warning: trigger conditions, clear conditions, in/out of combat, priority when several apply.
- Slash commands: inputs, validation, output messages.
- Saved data shape and defaults (a stored-data format, so changes to it are one-way doors).
- Target client: World of Warcraft: Forever 1.60.1 (`## Interface: 16001`) and which APIs it may restrict.
- Out of scope (e.g. non-Hunter classes, auto-dropping Cheetah, which needs a player action).

**Sources:** `README.md` (features, commands, manual test checklist), `CHANGELOG.md`, `EspiHunterTools.lua`, git history (`git log`).

**Door:** [2-way]. A doc only.

**Open questions (user only):**
- Is the alert priority order intended or incidental?
- Should non-Hunters get any message, or stay silent?
- Which support/donation links are canonical (toc `X-Donate` holds only BTC; README and the `links` panel list Venmo, GitHub Sponsors and BTC)?

**Suggested scope:** In: behavior spec for current features. Out: new features, code changes.
