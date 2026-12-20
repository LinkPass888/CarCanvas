# Changelog

**English** · [简体中文](CHANGELOG.zh.md) · [日本語](CHANGELOG.ja.md)

## 3.0.4 — build 12

### Added
- **Exploit switch.** Settings now offers worse_query (default, iOS/iPadOS 26.0–27.2.1) or hotd0g (15.0–27.3).

## 3.0.3 — build 11

### Fixed
- **Would not open on iOS 16 (#3).** The build target was mistakenly set to iOS 26, crashing on older systems; it now builds for iOS 16.0.

### Changed
- **README tutorial and limitations updated.** The guide now matches cache locking, the Backups tab and the Replace button; the obsolete six-wallpaper cache limit is gone.

## 3.0.2 — build 10

### Added
- **Sandbox Token (blobswap).** Paste and activate a sandbox token from YangJiiii/blobswap (the hotd0g activation helper) in Settings. Activate once and CarCanvas runs with any Bundle ID, no longer tied to the exact App ID in your signing certificate. View the active token paths or clear imported tokens. The entry sits under the guide in Settings.

### Fixed
- **Lock flags restored when a cache clear rolls back.** If clearing fails and rolls back, wallpapers no longer lose their locked state.

### Changed
- **Credits now include YangJiiii / blobswap.**

## 3.0.1 — build 9

### Added
- **Lock wallpaper caches.** Each wallpaper can be locked against system cleanup, with a red lock button and a red lock badge on locked previews. Without locking, only 6 wallpaper files are cached; each locked file lets you keep one more, up to all 12. At most 6 can stay unlocked; any more are cleared by the system. The header shows the wallpaper total and locked/unlocked counts (red once 6 are unlocked), with Lock All and Unlock All.
- **Backups tab.** Backups get their own bottom tab (Wallpapers / Backups / Settings) with a total count and Restore All. Long-press a backup for its preview and a Restore button to restore just that one. A backup is saved only the first time a file is read and never overwritten; backups stay even after their wallpaper is deleted.
- **Respring prompt after clearing.** After clearing the CarPlay wallpaper cache, choose to respring now or later.

### Changed
- **Wallpaper layout.** Two-column grid sorted by filename (same prefix together, Light before Dark) with tail-truncated names. Tapping the image no longer replaces; Lock and Replace are equal-width text buttons with normal hit areas. Clear is an X at the preview's bottom-left, shown only after replacing. The applied badge no longer stays, and only dimensions are shown under the filename, not the cache file size.
- **Backup sorting.** Backups are also sorted by filename, Light before Dark.
- **Hints and guide.** The wallpaper tab and guide now explain downloading the cache and the locking rules: switch wallpapers in CarPlay first if none appear; the hint hides once all 12 are cached. The clear-cache confirmation now pops from its button.
- **Vehicle identification removed.** The cache is not split per vehicle; everything is listed together and pairing records are no longer read.
- **File access via hotd0g.** All file reads and writes go through hotd0g, and connections retry each combination directly instead of probing first.
- **README cleanup.** Removed old-exploit notes (App Group signing requirement, worse_query credit, vehicle separation).

## 3.0.0 — build 8

### Added
- **Pinch to zoom in crop.** Pinch to zoom the photo (1–5×), double-tap to reset; dragging tracks your finger, panning down no longer pulls the sheet, and the crop page now opens full-screen.

### Changed
- **New exploit.** Switched to hotd0g; the system requirement is now iOS 16.0–27.3 RC; later versions are not blocked.
- **Interface redesign.** Wallpapers are full-width preview cards with pending/applied badges; tap a preview to replace it. Restore and Clear sit side by side at equal width. Settings rows gained icons, the guide is five equal-width step cards, and the accent color is unified blue.
- **Redrawn icon.** Same background, redrawn car front, in light and dark versions.
- **Crop layout.** A tighter top section gives the crop area more room, and all 8 ratio options fit in two rows without scrolling.

Thanks to hotd0g.

## 2.1.2 — build 7

### Changed
- **High-contrast adaptive crop frame.** Redesigned the crop overlay with dual-contrast borders, bold corner brackets and rule-of-thirds guides over an adaptive light/dark stage and 50% outer scrim, staying legible across pure white, pure black and busy wallpapers while highlighting the active size or ratio preset.
- **Smoother crop dragging.** Cached the static crop overlay during gestures and lowered the drag activation threshold to 1pt to eliminate initial stutter.
- **Versioned release IPA filename.** Packaged unsigned IPA artifacts now include the version string (`CarCanvas-v<version>-unsigned.ipa`, e.g. `CarCanvas-v2.1.2-unsigned.ipa`).



**Install:** add the source `https://linkpass888.github.io/Sideload/source.json` in AltStore / SideStore / Feather to install and update directly, no manual IPA download needed. Landing page <https://linkpass888.github.io/Sideload/>

## 2.1.1 — build 6

### Added
- **Remembered crop resolution.** Confirming a custom pixel size or aspect-ratio preset saves that resolution for subsequent crops across launches. Confirming **System size** clears the saved resolution and restores per-file defaults.

### Fixed
- **Crop frame, presets and CJK input.** Narrow portrait ratios no longer overflow the preview area, switching between aspect-ratio presets no longer shrinks the resolution, and full-width digits or pasted spaces are accepted.
- **Panoramic photo support.** Source images wider or taller than 16,384 pixels are downsampled cleanly instead of failing on confirmation.
- **Reload overlay recovery.** The interface-reload overlay stops when backgrounded so returning from the lock screen does not re-trigger it, and exposes a **Close** button after 5 seconds if the reload does not occur.
- **Accurate staged metadata and version display.** Pending edits show their staged byte size, photo preparation displays a loading state, and Settings reads the live app version instead of a stale label.

## 2.1.0 — build 5

### Added
- **Custom crop size.** Two pixel inputs above the crop frame set the export size, defaulting to the system wallpaper resolution. An invalid size disables confirmation.
- **Aspect-ratio presets.** Common landscape, portrait and square ratios are offered below the frame.

### Changed
- **Actual resolution is shown.** The metadata row lists the file size, the wallpaper's true resolution and the pending status in that order.
- **The log survives backgrounding.** The in-memory log is cleared only when the app terminates, so it can still be copied out after a trip to the background.

### Known limitations
- **Vehicle separation is not possible.** CarPlay's pairing record is not inside any app container and the current sandbox capability cannot read it, so all caches are listed together.
- **At most six wallpapers are cached.** CarPlay keeps only the wallpapers currently selected in its picker.