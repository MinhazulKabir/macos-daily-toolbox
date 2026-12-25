# MacPhotoView — Photo viewer and editor for macOS

[Setup](../README.md#setup) · [Uninstall](#uninstall) · [Install script](MacPhotoView.command) · [Swift source](MacPhotoView.app/Contents/Resources/Sources/)

## Install

```bash
bash mac-photo-view/MacPhotoView.command
```

## Resize a photo for sharing

1. Open a photo with `Cmd+O` or a folder with `Shift+Cmd+O`.
2. Press `C` to crop. Drag to frame the image, then press `Return` to apply or `Esc` to cancel.
3. Press `E` to adjust light, color and sharpness. Press the backslash key to compare the edit with the original.
4. Press `Cmd+S`, choose JPEG or PNG and enter a new filename. **Max Size** limits the longest side to 2048, 1920 or 1080 pixels. Choose **Original** to skip resizing.

## Browse a folder

| Keys | Action |
| --- | --- |
| Left and right arrows | Previous or next image |
| `B` | Toggle the filmstrip |
| `0` or `1` | Fit to window or view at actual size |
| `I` | Inspect image details |
| `Space` | Start or pause a slideshow |

The viewer opens JPEG, PNG, WebP, GIF, BMP, TIFF, HEIC and HEIF. Camera RAW support depends on macOS and your camera model.

## Uninstall

Quit MacPhotoView first, then run from the repository root:

```bash
bash mac-photo-view/MacPhotoView.command --uninstall
```

Or run `bash MacPhotoView.command --uninstall` from this folder (`-u` and `uninstall` also work). This stops running processes, unregisters the app from LaunchServices, deletes `/Applications/MacPhotoView.app` (and `~/Applications/MacPhotoView.app` if present), and clears caches, Application Support data, preferences, saved state, HTTP/WebKit storage, logs and crash reports. Your personal photos are never modified.
