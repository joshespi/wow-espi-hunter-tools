# Changelog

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
