# AvroMac — Bangla keyboard for macOS

[Setup](../README.md#setup) · [Uninstall](#uninstall) · [Install script](AvroMac.command) · [Swift source](AvroMac.app/Contents/Resources/Sources/)

## Install for your account

```bash
bash avromac-bangla-keyboard/AvroMac.command
```

AvroMac installs in `~/Library/Input Methods`.

## Enable the keyboard

1. Open **System Settings → Keyboard → Text Input**. Click **Edit** beside Input Sources.
2. Click **+**, search for **Avro Keyboard** or **Bangla**, then click **Add**.
3. Select Avro from the menu bar. If it is missing, log out and back in.

Before uninstalling, switch keyboards and remove Avro from Input Sources.

## Try phonetic typing

Choose **Avro Phonetic** and type `bangla` in TextEdit. The preview shows matching words as you type.

| Key | Action |
| --- | --- |
| `Tab` or `Shift+Tab` | Move to the next or previous suggestion |
| `Space` | Accept the word and add a space |
| `Return` | Accept the word without a space |
| `Esc` | Cancel the current word |

Prefer a [fixed layout](AvroMac.app/Contents/Resources/layouts/)? Choose Avro Easy, Bornona, Munir Optima, National (Jatiya) or Probhat from the input menu.

## Test the keyboard

```bash
bash avromac-bangla-keyboard/AvroMac.command --test
```

The [test suite](AvroMac.app/Contents/Resources/Tests/AvroTestRunner.swift) uses separate settings and checks word suggestions, layouts and macOS input events.

## Uninstall

Switch to another keyboard layout first, then run from the repository root:

```bash
bash avromac-bangla-keyboard/AvroMac.command --uninstall
```

Or run `bash AvroMac.command --uninstall` from this folder (`-u` and `uninstall` also work). This removes AvroMac from macOS Input Sources (`com.apple.HIToolbox`), stops running processes, unregisters it from LaunchServices, deletes `~/Library/Input Methods/AvroMac.app`, clears caches, Application Support data, preferences (including leftover `com.avro.tests.*` test domains), saved state, logs, crash reports, temp files and fonts tracked as newly installed by AvroMac, then refreshes the input menu bar. Log out and back in if **Avro Keyboard** still appears in System Settings.
