# Changelog

## 0.6.1

- If your saved alert sound and the raid warning are both missing from the client, the first available sound now plays instead of none.
- The settings window shows the alert size to two decimals, so a size set with `/eht scale` is no longer rounded.
- The ammo switch in the settings window is now labeled "Low or no ammo", since it controls both warnings.

## 0.6.0

- `/eht` on its own now opens a settings window. `/eht help` prints the command list.
- New warning: "Low ammo" out of combat when your equipped ammo drops below 200, and "Out of ammo" in or out of combat. It is on by default. Turn it off in the settings window, or change the level with `/eht ammo <50-2000>`.
- Each warning can now be turned off: missing or dead pet, yellow happiness, red happiness, Cheetah and ammo.
- Added a choice of alert sounds, in the settings window or with `/eht sound <name>`.
- Added `/eht test`, which shows a test alert for 5 seconds.
- `/eht reset` now restores every setting, not only position, scale and sound.
- Damaged saved settings are replaced with their defaults on load.

## 0.5.2

- Removed the "Check Cheetah - buff data restricted" alert, which could stay up for a whole fight. When the client hides aura data in combat, the addon now shows "Drop Aspect of the Cheetah" for 5 seconds if Cheetah was last known to be on, and nothing otherwise.
- The optional alert sound now plays only when a new warning appears, not when one of two warnings clears.

## 0.5.1

- Alerts keep working if the macros feature fails to load, for example when the addon is updated while the game is running. `/espihunter macros` then asks you to restart the game.
- Added the highest rank of Aspect of the Hawk to `EHT Aspect`.
- Alerts now use their own fade animation instead of one shared with Blizzard's UI.
- The addon description now mentions the macros and support panel.

## 0.5.0

- New macros: `EHT Pet` (your pet attacks; hold Shift to call it back) and `EHT Mend` (casts Revive Pet if your pet is dead or missing, otherwise Mend Pet).

## 0.4.0

- New macros: `EHT Aspect` (Aspect of the Hawk in combat, Aspect of the Cheetah out of combat) and `EHT Trap` (sets your pet to passive, then casts Freezing Trap).
- The first time a macro can be created, a popup offers to open the macros panel. It shows once per account.

## 0.3.0

- Added `/espihunter macros`: a panel (and `macros list` / `macros create <key>`) that creates ready-made character macros. First macro: `EHT Mark` sends your pet and casts Hunter's Mark.
- Fixed "Check Cheetah - buff data restricted" showing in combat when Cheetah was already off. The addon now remembers Cheetah's state from before combat.

## 0.2.2

- Added `/espihunter links`: a panel with copyable Discord and donation links.
- Added Venmo and GitHub Sponsors as donation options.

## 0.2.1

- Fixed a Cheetah warning that could linger after switching aspects when the client restricted aura data.

## 0.2.0

- Added `/espihunter` commands: `unlock`, `lock`, `scale`, `sound`, `reset`. Position, scale and sound are saved.
- Alerts fade in and can optionally play a sound when a new warning appears.
- Alerts hide on flight paths and in vehicles.
- Added guards for missing or restricted APIs, and one refresh per frame when events burst.
- The addon now prints a message if the client lacks the APIs it needs.
- Added an addon icon.
- Added a CurseForge release workflow and packaging config. The changelog is now included in packaged releases.

## 0.1.0

- First version: missing/dead pet, pet happiness and Aspect of the Cheetah warnings.
