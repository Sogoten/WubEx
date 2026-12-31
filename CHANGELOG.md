# Changelog

WubEx is a modified fork of Wuber (Copyright (c) 2026 Anita Lift), licensed under GPL-3.0-only.

## Unreleased (2026-12-31)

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
- Step 1 tested in game: looks fine.
- The first Picklock tab was tested in game; the new look has not been.

## To do
1. Test the Picklock tab in game.
2. Check Wuber's own auto-reply against the auto-send and safeguard rules.
3. Mage portals tab (new; food and water already exists).
