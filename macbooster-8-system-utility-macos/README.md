# MacBooster 8 — Storage and startup tools for macOS

[Setup](../README.md#setup) · [Uninstall](#uninstall) · [Install script](MacBooster8.command) · [Swift source](MacBooster%208.app/Contents/Resources/Sources/)

## Install

```bash
bash macbooster-8-system-utility-macos/MacBooster8.command
```

## Choose a scan

| Tool | What it finds |
| --- | --- |
| Duplicate Finder | Files with identical contents |
| Photo Sweeper | Visually similar photos |
| Large & Old Files | Files that match your size and age filters |
| Startup Optimization | Login items and background services |

To try **Duplicate Finder**, put two copies of a small file in a test folder. Click **Browse**, select the folder and click **Scan**. The two files should appear in one group. Review their paths before removing either copy.

## Recover a file

Keep **Always Move to Trash** enabled in **Tools & Restore → Preferences**. To undo a removal, open **Action History & Restore** and click **Restore** while the file is still in the Trash.

> [!WARNING]
> Restore anything you need before uninstalling. The uninstaller deletes the recovery history and removes the app from both `/Applications` and `~/Applications`.

## Check system status in Terminal

```bash
app="/Applications/MacBooster 8.app"
[ -d "$app" ] || app="$HOME/Applications/MacBooster 8.app"
"$app/Contents/MacOS/MacBooster8-bin" --self-test
"$app/Contents/MacOS/MacBooster8-bin" status
```

## Uninstall

Restore any files you need and quit MacBooster 8 first, then run from the repository root:

```bash
bash macbooster-8-system-utility-macos/MacBooster8.command --uninstall
```

Or run `bash MacBooster8.command --uninstall` from this folder (`-u` and `uninstall` also work). This stops running processes, unregisters the app from LaunchServices, deletes `/Applications/MacBooster 8.app` and `~/Applications/MacBooster 8.app`, and clears Application Support data (`MacBooster8`, `MacBooster8Mirror`, `com.iobit.MacBooster8`), `~/.macbooster8`, `~/.macbooster8_mirror`, caches, preferences, saved state, HTTP/WebKit storage, logs, crash reports and temp files. If `~/.macbooster8_trash` exists, it is kept safe so fallback deleted files are not lost.
