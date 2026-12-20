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

## Snap vs. Divvy vs. built-in tiling

Since macOS Sequoia, macOS has had window tiling built in. You can drag a window to a screen edge, use **Window → Move & Resize**, or press <kbd>Fn</kbd> <kbd>⌃</kbd> with an arrow key to snap to a half. For many people that's enough, and you should try it before installing anything.

Snap is for when the built-in layouts aren't the ones you want.

|                       | Snap                                  | macOS built-in                                | Divvy 1.5                        |
| --------------------- | ------------------------------------- | --------------------------------------------- | -------------------------------- |
| Install               | Build from source                     | ✅ Nothing to install                          | App Store, paid                  |
| Apple Silicon         | ✅ Native arm64                        | ✅                                             | ❌ Intel only, needs Rosetta 2   |
| Maintained            | ✅                                     | ✅                                             | ❌ No updates in years           |
| Layouts               | Any size or position you define       | Fixed set: full, halves, quarters             | Any, chosen on a grid            |
| Keyboard flow         | One hotkey, then a digit              | A separate chord for each layout              | Shortcut per layout, or the grid |
| Shows a preview       | ✅ Panel with every layout             | ❌                                             | ✅ Grid panel                    |
| Mouse                 | Not needed                            | ✅ Drag to edges                               | ✅ Drag on the grid              |
| Menu bar / Dock icon  | None, runs invisibly                  | None                                          | Menu bar icon                    |
| Config                | Plain JSON you can version and diff   | System Settings                               | GUI preferences                  |
| Source                | ~500 lines of Swift, all in this repo | Closed                                        | Closed                           |

**Compared with macOS,** Snap's advantage is custom layouts behind a single shortcut. macOS can't put a window at a quarter or three quarters of the screen's width, or at a centered 50% width. Each built-in layout also needs its own chord to remember. With Snap you remember one hotkey, and the panel shows you the rest. macOS wins on zero setup and mouse-driven tiling, and you can use both side by side.

**Compared with Divvy,** Snap is intentionally smaller. It has no drag-to-select grid and no separate global shortcut per layout. One hotkey and ten slots cover the everyday workflow with almost nothing to configure.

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

## Themes

Pick the panel's look in `~/.config/snap/settings.json`. Snap creates the file on first run and re-reads it every time you press the hotkey, like the layouts file:

```json
{
  "theme": "tokyo-night"
}
```

| Theme         | Look                                                                     |
| ------------- | ------------------------------------------------------------------------ |
| `tokyo-night` | Plum and rose glow. The default.                                         |
| `matrix`      | Black with bright phosphor green.                                        |
| `rainbow`     | Black, with each layout in its own color from red to violet and a rainbow border. |
| `mr-robot`    | Black, with each layout drawn as a wall of red bricks.                   |
| `system`      | Matches macOS: your accent color, light or dark mode, and SF Pro text.  |

<table>
  <tr>
    <td align="center"><img src="docs/theme-tokyo-night.png" alt="Tokyo Night theme"><br><code>tokyo-night</code></td>
    <td align="center"><img src="docs/theme-matrix.png" alt="Matrix theme"><br><code>matrix</code></td>
  </tr>
  <tr>
    <td align="center"><img src="docs/theme-rainbow.png" alt="Rainbow theme"><br><code>rainbow</code></td>
    <td align="center"><img src="docs/theme-mr-robot.png" alt="Mr Robot theme"><br><code>mr-robot</code></td>
  </tr>
</table>

An unknown name falls back to `tokyo-night` and is noted in `~/Library/Logs/Snap.log`.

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

On first launch, macOS asks you to grant Snap access to control your Mac, which it needs to move other apps' windows. Allow it in **System Settings → Privacy & Security → Device Control and Data Access**. Before macOS 27, the list is called **Accessibility**. To open it from Terminal:

```sh
open "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
```

> **Tip:** If you have an Apple Development certificate in your keychain, `install.sh` signs with it. The access grant then survives rebuilds. With the ad-hoc signature, macOS treats each rebuild as a new app and you have to grant access again.

To uninstall:

```sh
./uninstall.sh
```

This removes the app and the LaunchAgent but keeps your layouts and settings files.

## Troubleshooting

**<kbd>⌘</kbd> <kbd>⇧</kbd> <kbd>Space</kbd> opens Siri instead.** Recent versions of macOS bind this shortcut to *Ask Siri about active window*. Turn it off in **System Settings → Keyboard → Keyboard Shortcuts → Screenshots**.

**The panel appears but windows don't move.** Snap doesn't have access to control your Mac. Remove Snap from the **Device Control and Data Access** list (**Accessibility** before macOS 27), add `~/Applications/Snap.app` again, and run `./install.sh`.

**Anything else.** Snap writes startup and error messages to `~/Library/Logs/Snap.log`.

## License

[MIT](LICENSE)
