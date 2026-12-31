# Changelog

WubEx is a modified fork of Wuber (Copyright (c) 2026 Anita Lift), licensed under GPL-3.0-only.

## 1.0.2
- Picklock: the game flashes on any whisper, group invite or trade while you are online.

## 1.0.1 (2026-12-31)

### Added
- `WubEx/Media/LICENSE-MIT.txt`: the MIT notice for Wuber's textures, mentioned in `NOTICE`.
- Credit in `NOTICE`: LockSmith Express is by Sogoten.

### Changed
- Wuber's auto-reply and ride thank-you whisper are off by default (saved choices are kept).
- Rider lines (greeting, pay reminder) are sent only by your click.

### Removed
- Automatic sending of rider lines and the "You're next" message.
- In-game "newer version" notes.

## 1.0.0 (2026-12-31)

WubEx's own version, shown in the addon list, the footer and `/wubex status`. The network version stays 4.2.0.

### Fixed
- Picklock, LockSmith page: long texts wrap instead of being cut with "...".
- Clearer explanation of how "Post ad" works.

### Added (Picklock)
- Picklock tab, ported from LockSmith Express 1.4.4 (MIT), with `/picklock` and `/picklock ad`.
- Same network names (`LSEXP1`, `LSExpressNet`); own settings (`WubExPicklockDB`).
- Redrawn with WubEx's own theme (cards, fonts, switches, skins); lock icon on the tab. LockSmith Express images are not needed.
- Not carried over: minimap button, OneForAll entry, Christmas border.

### Changed
- Base: Wuber 4.2.0. Folder, TOC, saved variables (`WubExDB`), textures paths, visible texts and locale keys renamed to WubEx.
- `/wuber` is now `/wubex` (`/ride` stays).
- Update address is `github.com/Sogoten/WubEx`.
- Wuber logo, wordmark, crest, badge, header and Eats sign replaced with WubEx artwork.

### Removed
- Founder tie-break in driver sorting.
- "Get it on CurseForge" update notice.
- `X-Curse-Project-ID`, BagMarks tests.

### Added
- `NOTICE` for the modified fork.

### Kept for compatibility
- Addon prefixes, hidden channels, `[Wuber]` chat tags, mail subject "Wuber", community name, "Wuber Helper".
- Version number 4.2.0 (other players' addons gate features on it).

### Not tested
- Step 1 and the redrawn Picklock tab were seen in game.
- Text wrapping, version display and the 1.0.1 changes have not been seen in game.

## To do
1. Test 1.0.1 in game.
2. Ask about Wuber's sounds (kept for now).
3. Mage portals tab (new; food and water already exists).
