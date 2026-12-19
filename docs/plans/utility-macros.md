> Delete this file once every section below is done (or moved elsewhere). Remove a section as soon as it's completed.

# Feature plan: Hunter utility macros (follow-ups)

## More catalog entries

**Why:** v1 ships only `EHT Mark`. Adding a macro is a one-entry change to the `MACROS` table in `EspiHunterTools.lua` (key, `EHT ` name, icon, desc, spellIDs, English spellName, body template with `{spell}`).

**Where:** `MACROS` table in `EspiHunterTools.lua`; README checklist item 5.

**Candidates (user to pick which they actually use):**
- Pet attack/follow toggle on one key (`/petattack` / modifier `/petfollow`).
- Mend Pet / Revive Pet combined (cast Revive Pet if dead, else Mend Pet).
- Feed Pet with a named food (`/cast Feed Pet` + `/use <food>`), maybe filled from bags.
- Auto Shot + Hunter's Mark opener / stop-casting Feign Death.
- Aspect swap (Hawk / Cheetah).
- Trap macros (Freezing Trap with `/petpassive` to avoid breaking it).

**Door:** [2-way] per entry, but each new `EHT ` name is a [1-way] contract once shipped.

**Open questions (user):**
- Does the 1.60.1 client support macro conditionals beyond `[combat]`/`[nocombat]` (README's Cheetah macro uses those), e.g. `[@pet,dead]`, `[mod:shift]`? Test in-game; decides which candidates are possible.
- Which candidates to add.

**Suggested scope:** In: new catalog entries. Out: changes to the macros panel or ownership rules.
