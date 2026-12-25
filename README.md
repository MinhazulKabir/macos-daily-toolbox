# macOS Daily Toolbox

Five native Mac apps built with Swift and AppKit. Install only the ones you need.

| App and install guide | What you can do |
| --- | --- |
| [7-Zip for macOS](7-zip-archive-manager-macos/README.md) | Create, test and extract archives from Finder. |
| [AvroMac](avromac-bangla-keyboard/README.md) | Type Bangla using phonetic input or a fixed keyboard layout. |
| [MacPhotoView](mac-photo-view/README.md) | Browse a photo folder, edit images and export smaller copies. |
| [MacBooster 8](macbooster-8-system-utility-macos/README.md) | Find duplicate files, review disk usage and manage login items. |
| [MacIDM](macidm-download-manager-macos/README.md) | Schedule web and BitTorrent downloads and limit bandwidth. |

## Setup

You need **macOS 14 Sonoma or later** on Apple silicon or Intel.

1. Open Terminal. If you need Apple's Command Line Tools, run `xcode-select --install` and finish the installation.
2. Choose **Code → Download ZIP** on GitHub, unzip the file and open the folder in Terminal. If you use Git, run the following instead.

   ```bash
   git clone https://github.com/MinhazulKabir/macos-daily-toolbox.git
   cd macos-daily-toolbox
   ```

3. From the folder containing this README, run the **Install** command in your app’s guide. The script builds the app on your Mac and may replace an existing copy.

## Update

Quit the app first, extract the latest ZIP or run `git pull --ff-only`, then rerun the app’s install command from the updated folder.

## Uninstall

Each app’s `.command` script removes the app, LaunchServices entry, caches, preferences, Application Support data, saved state, WebKit/HTTP storage, logs, crash reports and temp files in one step.

Quit the app first (for AvroMac, switch to another keyboard layout first), then run the matching command from this folder:

```bash
bash 7-zip-archive-manager-macos/Install_7Zip.command --uninstall
bash avromac-bangla-keyboard/AvroMac.command --uninstall
bash mac-photo-view/MacPhotoView.command --uninstall
bash macbooster-8-system-utility-macos/MacBooster8.command --uninstall
bash macidm-download-manager-macos/MacIDM.command --uninstall
```

You can also use `-u` or `uninstall` instead of `--uninstall`. Personal files such as photos and completed downloads in `~/Downloads/MacIDM` are kept safe.

## Development

Edit the Swift files under `Contents/Resources/Sources/` inside the project’s `.app` folder. Rebuild with the installer and test on macOS.
