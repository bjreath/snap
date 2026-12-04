<p align="center">
  <img src="docs/icon.png" width="128" alt="Snap icon">
</p>

<h1 align="center">Snap</h1>

<p align="center">
  <b>Keyboard-driven window tiling for Apple Silicon Macs.</b><br>
  Press <kbd>⌘</kbd> <kbd>⇧</kbd> <kbd>Space</kbd>, then a number. That's the whole interface.
</p>

<p align="center">
  <img src="docs/panel.png" width="720" alt="Snap's layout picker floating over the desktop">
</p>

---

## Why

For years, [Divvy](https://mizage.com/divvy/) was the way to tile windows on a Mac: one global shortcut, a panel, a keypress, done. But Divvy hasn't been updated in years. It ships as an Intel-only binary that runs only under Rosetta 2, and Apple is winding Rosetta down.

Snap keeps the part of Divvy that people actually use day to day, the **shortcut → number → snapped window** reflex. It's a native arm64 app, written from scratch in about 500 lines of Swift.

## How it works

1. Focus any window.
2. Press <kbd>⌘</kbd> <kbd>⇧</kbd> <kbd>Space</kbd>. A small panel appears with a preview of each layout.
3. Press a digit. The window snaps into place, and the tile you picked lights up as the panel fades out.

<p align="center">
  <img src="docs/panel-selected.png" width="720" alt="Layout 1 selected in the Snap panel">
</p>

Press <kbd>Esc</kbd> to cancel. The panel also closes on its own after 4 seconds.

The window snaps to the display it's mostly on. The menu bar and Dock are left alone, because Snap uses the screen's visible area.

## Snap vs. Divvy

|                        | Snap                                   | Divvy 1.5                          |
| ---------------------- | -------------------------------------- | ---------------------------------- |
| Apple Silicon          | ✅ Native arm64                        | ❌ Intel only, needs Rosetta 2     |
| Maintained             | ✅                                      | ❌ No updates in years             |
| Price                  | Free, MIT licensed                     | Paid                               |
| Menu bar / Dock icon   | None, runs invisibly                   | Menu bar icon                      |
| Layout config          | Plain JSON you can version and diff    | GUI preferences                    |
| Pick a layout by       | Number keys                            | Shortcuts, or dragging on a grid   |
| Source                 | ~500 lines of Swift, all in this repo  | Closed                             |

Snap is intentionally smaller than Divvy. It has no drag-to-select grid and no per-layout global shortcuts. One hotkey and ten slots cover the everyday workflow with almost nothing to configure.

## Layouts

Layouts live in `~/.config/snap/layouts.json`. Snap creates the file on first run and re-reads it every time you press the hotkey, so edits take effect immediately without a restart.

Each key is a digit from `0` to `9`. Each value is `[x, y, width, height]` as fractions of the screen, measured from the top-left corner:

```json
{
  "0": [0, 0, 1, 1],
  "1": [0, 0, 0.5, 1],
  "2": [0.5, 0, 0.5, 1],
  "3": [0, 0, 0.25, 1],
  "4": [0.25, 0, 0.75, 1]
}
```

| Key | Layout                   |
| --- | ------------------------ |
| `0` | Full screen              |
| `1` | Left half                |
| `2` | Right half               |
| `3` | Left quarter             |
| `4` | Right three quarters     |

Some more to add:

```json
"5": [0, 0, 1, 0.5],
"6": [0, 0.5, 1, 0.5],
"7": [0.25, 0.1, 0.5, 0.8],
"8": [0, 0, 0.333, 1],
"9": [0.333, 0, 0.667, 1]
```

These are the top half, bottom half, a centered window, the left third and the right two thirds.

## Install

Requirements:

- An Apple Silicon Mac on macOS 14 or later
- Xcode Command Line Tools: `xcode-select --install`

Then build and install:

```sh
git clone https://github.com/bjreath/snap.git
cd snap
./install.sh
```

`install.sh` does the following:

- Compiles Snap and draws its icon
- Signs the app
- Copies the app to `~/Applications/Snap.app`
- Registers a LaunchAgent so Snap starts at login and restarts if it crashes

On first launch, macOS asks you to grant Snap **Accessibility** access, which it needs to move other apps' windows. Allow it in **System Settings → Privacy & Security → Accessibility**.

> **Tip:** If you have an Apple Development certificate in your keychain, `install.sh` signs with it. The Accessibility grant then survives rebuilds. With the ad-hoc signature, macOS treats each rebuild as a new app and you have to grant access again.

To uninstall:

```sh
./uninstall.sh
```

This removes the app and the LaunchAgent but keeps your layouts file.

## Troubleshooting

**<kbd>⌘</kbd> <kbd>⇧</kbd> <kbd>Space</kbd> opens Siri instead.** Recent versions of macOS bind this shortcut to *Ask Siri about active window*. Turn it off in **System Settings → Keyboard → Keyboard Shortcuts → Screenshots**.

**The panel appears but windows don't move.** Snap doesn't have Accessibility access. Remove Snap from the Accessibility list, add `~/Applications/Snap.app` again, and run `./install.sh`.

**Anything else.** Snap writes startup and error messages to `~/Library/Logs/Snap.log`.

## License

[MIT](LICENSE)
