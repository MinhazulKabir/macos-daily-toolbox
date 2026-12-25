# 7-Zip for macOS

[Setup](../README.md#setup) · [Uninstall](#uninstall) · [Install script](Install_7Zip.command) · [Swift source](7-Zip.app/Contents/Resources/Sources/)

## Install

```bash
bash 7-zip-archive-manager-macos/Install_7Zip.command
```

## Create and check a ZIP

1. Right-click a folder in Finder and choose **Quick Actions → 7-Zip**.
2. Click **Add to Archive**, choose **ZIP** and save the file.
3. In 7-Zip, select the archive and press `Cmd+T` to test it. Use `Cmd+E` to extract it into a new folder.

**Extract Here** can overwrite files with matching names.

For downloaded archives, use `Cmd+K` to compare the SHA-256 checksum with the publisher’s value.

## Archive formats

ZIP, TAR, TAR.GZ, TAR.BZ2 and TAR.XZ are built in. To create `.7z` archives, select an existing `7zz` executable in **Tools → Options**.

## Run the installed self-test

```bash
"/Applications/7-Zip.app/Contents/MacOS/7-Zip-bin" --self-test
```

## Uninstall

Quit 7-Zip first, then run from the repository root:

```bash
bash 7-zip-archive-manager-macos/Install_7Zip.command --uninstall
```

Or run `bash Install_7Zip.command --uninstall` from this folder (`-u` and `uninstall` also work). This stops running processes, unregisters the app from LaunchServices, deletes `/Applications/7-Zip.app` (and `~/Applications/7-Zip.app` if present), removes all Finder Quick Action workflows from `~/Library/Services`, refreshes the Services menu, and clears caches, Application Support data, preferences, `~/.7zip_mac_config.json`, saved state, HTTP/WebKit storage, logs, crash reports and temp files.
