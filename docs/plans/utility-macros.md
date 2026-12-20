> Delete this file once every section below is done (or moved elsewhere). Remove a section as soon as it's completed.

# Feature plan: Hunter utility macros (follow-ups)

## Macros that need untested conditionals

**Why:** The user wants these two macros, but they need macro conditionals beyond `[combat]`/`[nocombat]`, and nobody has checked yet whether the 1.60.1 client supports them. `EHT Mark`, `EHT Aspect` and `EHT Trap` already shipped in the catalog.

**Where:** `MACROS` table in `EspiHunterTools.lua` (entries list `spells = { { ids = {...}, name = "English name" }, ... }` and the body uses `{spell1}`, `{spell2}`); catalog table in `docs/SPEC.md` 5.2; README "Before uploading" checklist; CHANGELOG.

**Candidates (both picked by the user):**
- Pet attack/follow on one key: `/petattack`, or `/petfollow` with a modifier held. Needs `[mod]` / `[mod:shift]`. No spells, so the entry needs `spells = {}` (check the empty-spells path works: `FirstUnknownSpell` returns nil, so the macro is always learnable).
- Mend Pet / Revive Pet combined: cast Revive Pet if the pet is dead, else Mend Pet. Needs `[@pet,dead]` (or `[target=pet,dead]`) plus `;` clause separators.

**Door:** [2-way] per entry, but each new `EHT ` name is a [1-way] contract once shipped (renaming orphans players' copies). Pick names carefully, 16 characters max.

**Names (decided by the user, 2026-12-19):** `EHT Pet` for pet attack/follow (key `pet`), `EHT Mend` for Mend Pet / Revive Pet (key `mend`).

**Open questions (user):**
- Test in-game first: does `/petfollow [mod:shift]` work? Does `/cast [@pet,dead] Revive Pet; Mend Pet` (and the `target=pet` form) work? Only add the entries whose conditionals work.

**Suggested scope:** In: these two catalog entries plus SPEC/README/CHANGELOG lines. Out: changes to the macros panel or ownership rules.
