# Dock Folder

Native macOS AppKit app. A cloud agent cannot compile it, sign it, or put it in the Dock.

- Open a pull request. Do not push to `main`. Andy's Mac installs `main` by itself.
- Compile target is `arm64-apple-macosx26.0`. Link AppKit, Quartz, and QuickLookThumbnailing.
- Install path is `~/Applications/Dock Folder.app`, bundle id `com.andyylin.dockfolder`. Replace that bundle. Do not add a second Dock tile for the primary app. Do not run `killall Dock` in install scripts.
- One Dock icon shows one folder. Right-click the icon and choose **Add Another Folder…** to add more icons; each is its own app under `~/Applications/Dock Folders/` with a unique bundle id. The original icon stays. Adding or removing an extra icon restarts the Dock once. Dropping one folder on an icon still changes that icon only.
- Default folder for the primary app is Downloads. The right-click menu is the full Finder shortcut menu, not a trash-only menu.
- The panel must clear the magnified Dock icon. When magnification is on and the Dock is on the bottom, the panel bottom is `screen.frame.minY + largesize + 8`.
- A pull request is source. It is not an installed app.