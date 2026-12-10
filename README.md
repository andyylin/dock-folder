# Dock Folder

Dock Folder is a small native macOS app that puts one folder on your Dock. Click the icon and a list of that folder’s contents appears just above the Dock. Click the icon again, or click outside the list, and it hides. The list is drawn by the app — not Apple’s Dock stack fan.

## Screenshots

Click the Dock icon and the window opens just above it. These use a sample folder named Sample. They are not a real file list.

![List](docs/screenshots/list.png)

![Icons](docs/screenshots/icons.png)

![Thumbnails](docs/screenshots/thumbnails.png)

The default folder is your **Downloads** folder. You can pick another folder in **Dock Folder → Settings** (⌘,), from the Dock icon’s menu, or by dragging a folder onto the Dock icon. The app remembers your choice. One icon shows one folder.

Right-click or Control-click files in the list for a full shortcut menu: Open, Open With, Quick Look, Show in Finder, Get Info, Rename, Copy, Duplicate, Make Alias, Compress, Share, Tags, Move to Trash, and system Services. Click a file to open it; click a folder to browse inside the list (with a Back control). Return opens the selection.

## Requirements

- macOS 26 or later
- Apple silicon
- Xcode is optional. The install script builds with the Command Line Tools.

## Install

```bash
git clone https://github.com/andyylin/dock-folder.git
cd dock-folder
bash scripts/install-mac.sh
```

That replaces `~/Applications/Dock Folder.app`.

Andy's Mac checks this repo every few minutes and installs `main` when it moves. Pull requests do not install until they are merged.

## Open the project

1. Clone this repository.
2. Open `DockFolder.xcodeproj` in Xcode.

## Build and run

1. Select the **Dock Folder** scheme.
2. Choose **My Mac** as the run destination.
3. Press **⌘R** to build and run.

The app appears in the Dock. Its icon reflects the folder you chose.

## Keep it in the Dock

After building, drag **Dock Folder.app** from the Xcode Products folder (or **Derived Data**) to the Dock if you want a persistent shortcut separate from the Xcode run. While developing, running from Xcode is usually enough.

## Open the folder in Finder

Right-click or Control-click the Dock icon, then **Open in Finder**. The same item is in the **Dock Folder** menu when the app is in front.

## Change the folder

- **Settings:** Right-click the Dock icon and choose **Settings…**, or use **Dock Folder → Settings…** (⌘,). Click **Choose Folder…**, or **Use Downloads**.
- **Drag and drop:** Drop one folder onto a Dock Folder icon. That switches which folder that icon shows. Anything else dropped on the icon goes into the folder it already shows.

## More Dock icons

Right-click any Dock Folder icon and choose **Add Another Folder…**. Pick a folder. Each Dock icon is its own folder. The original icon stays as it was. Extra copies live under `~/Applications/Dock Folders/`. Adding or removing an extra icon makes the Dock blink once while it refreshes. On an extra icon, **Remove This Dock Icon…** deletes only that app copy, not the folder it shows.

Dropping one folder onto an icon still changes that icon only.

## Tests

In Xcode, press **⌘U** to run unit tests. Tests cover the file shortcut menu titles and that **Rename** is disabled when two files are selected.

## License

MIT — see [LICENSE](LICENSE).