# Espi Hunter Tools

A Hunter addon for World of Warcraft: Forever 1.60.1.

- **Pet status.** In combat, the addon warns when your pet is dead or missing. Missing-pet alerts start after you learn Call Pet. Out of combat, neither alert shows.
- **Pet happiness.** A living, summoned pet at yellow (Content) or red (Unhappy) triggers a feeding reminder in and out of combat. The reminder clears when the game reports green (Happy), or when happiness cannot be read.
- **Aspect of the Cheetah.** The addon warns if Cheetah is active when combat starts or if you turn it on during combat. It never warns out of combat. If the client withholds the aura state in combat, the alert uses the last known state and shows for 5 seconds. Dropping the aspect takes a player action.
- **Ammo.** With a bow, gun or crossbow equipped, the addon warns out of combat when your equipped ammo drops below 200 (adjustable), and in or out of combat when you run out.

Each warning can be turned off in the settings window. At most two warnings show at once, in the order pet, Cheetah, ammo.

## Install

Extract the `EspiHunterTools` folder directly into the Forever client's `Interface/AddOns` folder, usually under `World of Warcraft/_forever_`. Verify that `Interface/AddOns/EspiHunterTools/EspiHunterTools.toc` exists, then restart the client and enable **Espi Hunter Tools** from the character selection AddOns menu. Alerts appear above the center of the screen.

## Commands

Type `/espihunter` (or `/eht`) in chat to open the settings window. Add a word for a command:

- `help`: list the commands.
- `test`: show a test alert for 5 seconds. Not available in combat.
- `unlock` / `lock`: show the alert so you can drag it, then lock it in place.
- `scale <0.5-2>`: resize the alert.
- `sound on|off`: play a sound when a new warning appears. Off by default.
- `sound raid|ready|alarm|quest`: choose the sound and turn it on. Sounds your client lacks are not offered.
- `ammo <50-2000>`: set the ammo count below which the low ammo warning shows.
- `reset`: restore every setting to its default.
- `links`: show copyable support (Discord) and donation (Venmo, GitHub Sponsors, Bitcoin address) details in-game.
- `macros`: open a panel to create ready-made Hunter macros; also `macros list` and `macros create <key>`.

Alerts are hidden while you are dead, on a flight path or in a vehicle.

## Feedback and support

Request a feature or report a bug on the [Discord server](https://discord.gg/6QXzmaSjW).

## Donate

Donations are optional and appreciated.

- [Venmo](https://venmo.com/u/Josh-Espinoza-18)
- [GitHub Sponsors](https://github.com/sponsors/joshespi)
- Bitcoin (BTC) address `bc1q3742790fs0xe93nlcj3e4ta5m0fenykkt5euqq`

## Cheetah keybind

Create a macro with `/macro` and use it in place of the regular Cheetah action-bar button. Press it out of combat to turn Cheetah on. Press it in combat to remove Cheetah if active. Use the spell's localized name on non-English clients.

```text
#showtooltip Aspect of the Cheetah
/cancelaura [combat] Aspect of the Cheetah
/cast [nocombat] !Aspect of the Cheetah
```

## Before uploading to CurseForge

On a Hunter who knows Call Pet and Aspect of the Cheetah, check these in the live Forever client.

1. Enter combat without a summoned pet. Summon a healthy green pet and check that the missing-pet warning clears. If the pet dies, check for the death warning and verify it clears on revive or combat exit.
2. With a living pet at yellow or red happiness, check for a feeding reminder. Feed it until the default pet indicator turns green and check that the alert clears.
3. Enter combat with Cheetah already active. Press the macro in combat and check that the buff drops. Leave combat, then start a fresh fight with Cheetah off and press the macro to confirm it stays off. Try the alert outdoors and in an instance to check how aura restrictions affect it.
4. Type `/eht links`. Check that the panel opens, that each field copies with Ctrl+C, that typing does not change a field, and that Escape closes the panel.
5. Type `/eht macros`. On a fresh Hunter, create `EHT Mark` and check that it appears in `/macro`, the pet attacks and Hunter's Mark is applied. Open the panel again and check that it shows Installed. Edit the macro by hand and give it a custom icon, and check that it shows Update and asks to confirm. Accept and check that the text is replaced and the name and icon stay. Try to create it in combat and check that it is refused cleanly. With a full character macro tab, check for a clear error. On a level 1 Hunter without Hunter's Mark, check that the entry is greyed out.
6. Create `EHT Aspect`. Out of combat, press it and check that Cheetah turns on (and pressing again does not turn it off). In combat, press it and check that Hawk turns on. Check the icon shows the spell the next press will cast. Before level 20 (no Cheetah), check that the entry says to learn Aspect of the Cheetah.
7. Create `EHT Trap`. Press it and check that the pet goes passive and Freezing Trap is placed.
8. Create `EHT Pet`. With a target, press it and check that the pet attacks. Hold Shift and press it and check that the pet follows you. Hold Ctrl or Alt and press it and check that the pet still attacks. On a Hunter without Call Pet, check that the entry says to learn Call Pet.
9. Create `EHT Mend`. With the pet alive, press it and check that it casts Mend Pet. With the pet dead, press it and check that it casts Revive Pet. Let the corpse disappear, press it and check that it still casts Revive Pet.
10. Delete `EspiHunterToolsDB` from the account's SavedVariables. On a Hunter who knows Hunter's Mark but has no `EHT` macros, log in and check that the offer popup appears, that Yes opens the macros panel, and that it does not appear again after a `/reload`. Delete the saved data again, create all five macros first, log in, and check that no popup appears.
11. Type `/eht`. Check that every control takes effect at once and survives a `/reload`, that each switch hides only its own warning, and that Escape closes the window.
12. Type `/eht test`. Check that two lines show for 5 seconds and the chosen sound plays if sound is on. Start a fight during a test and check that only real warnings show.
13. Set `/eht ammo` just above your ammo count. Check that the warning shows, hides in combat, and returns afterwards without a second sound. Unequip all ammo and check that "Out of ammo" shows in combat. Unequip the ranged weapon and check that no ammo warning shows.

Upload `EspiHunterTools-<version>.zip` as a **Beta** file for **World of Warcraft → Forever → 1.60.1** in the CurseForge author dashboard after the live checks pass. The archive includes the addon's Lua source and manifest. [CurseForge submission guide](https://support.curseforge.com/support/solutions/articles/9000197241)
