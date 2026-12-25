# MacIDM — Download manager for macOS

[Setup](../README.md#setup) · [Uninstall](#uninstall) · [Install script](MacIDM.command) · [Swift source](MacIDM.app/Contents/Resources/Sources/)

## Install

```bash
bash macidm-download-manager-macos/MacIDM.command
```

## Start a download

| Source | What to do |
| --- | --- |
| Direct HTTP or HTTPS link | Press `Cmd+N`, paste the file URL and click **OK**. |
| BitTorrent | Press `Shift+Cmd+T` and choose a torrent file or paste a magnet link. |
| Links on a web page | Press `Cmd+G`, scan the page and choose **Add Selected to Queue**. |

For a direct link, confirm the **Save As** path and click **Start Download**. By default, MacIDM sorts files into category folders under `~/Downloads/MacIDM`.

## Schedule a transfer

Choose a queue and click **Download Later**. Open **Scheduler**, select the same queue and set a start time such as `22:30`. Keep MacIDM open and your Mac awake. To save bandwidth, set a speed limit in the transfer window.

> [!IMPORTANT]
> MacIDM stores download links and HTTP Basic Auth passwords as plain text in `~/Library/Application Support/MacIDM/state.json`. Keep this file private.

Finish pending downloads before uninstalling. Removal clears the queue and partial transfers.

## Uninstall

Quit MacIDM first, then run from the repository root:

```bash
bash macidm-download-manager-macos/MacIDM.command --uninstall
```

Or run `bash MacIDM.command --uninstall` from this folder (`-u` and `uninstall` also work). This stops running processes, unregisters the app from LaunchServices, deletes `/Applications/MacIDM.app` (and `~/Applications/MacIDM.app` if present), and clears caches, Application Support data (including `state.json`), preferences, saved state, HTTP/WebKit storage, logs and crash reports. Completed downloads in `~/Downloads/MacIDM` are kept safe.
