# How BLE91 works

This document explains what BLE91 changes on the watch, what it never touches, and how it protects itself. It is for readers who want to check the code. Each section names the files it describes.

## In short

- BLE91 is independent watch software and a phone app for the Ollee Watch One board. It works only on HW 01.05.00.
- It does not modify Ollee's software. It installs its own software in the same place.
- Ollee's bootloader stays as it is. BLE91 never writes to it.
- You can return to Ollee's official software.
- This repository contains none of Ollee's firmware, bootloader or app.

## Parts

| Part | Runs on | What it does |
|---|---|---|
| Ollee's bootloader | Watch | Receives new software over Bluetooth and writes it. The display shows `bOOt` |
| Kernel | Watch | BLE91's watch software: time, alarms, display, buttons, Bluetooth, control of the modes |
| Modes | Watch | Small programs added to the menus |
| App | Android and Mac | Pairing, settings, modes, updates |

The Bluetooth radio has its own software from ST and runs on a separate processor. BLE91 does not change that either.

## Memory layout

| Address | Contents | Does BLE91 write here? |
|---|---|---|
| `0x08000000` - `0x08006FFF` | Ollee's bootloader | **No** |
| `0x08007000` - `0x08026FFF` | Kernel, up to 128 KB | Not while running; the bootloader writes it during an update |
| `0x08028000` - `0x08067FFF` | 16 mode slots of 16 KB each | Yes |
| `0x080BE000` - `0x080BFFFF` | Settings and pairings, two pages | Yes |
| `0x080C0000` - `0x080CDFFF` | Data area of the official software | **No** |

Every flash write in the kernel passes one check. The check allows only the mode slots and the two settings pages, and rejects every other address:

```c
return pg == STORE_HOME || pg == STORE_TEMP
    || (pg >= MOD_PG_FIRST && pg < MOD_PG_END);
```

Code: [`watch/firmware/src/main.c`](../watch/firmware/src/main.c) (`fl_page_ok`), [`link.ld`](../watch/firmware/src/link.ld).

## First installation

1. The app connects to the watch and reads the board version.
2. If the version is not 01.05.00, the app stops. Nothing on the watch changes.
3. The app prepares the official software for the way back. If it is missing, the app says so before it erases anything.
4. The app says that Ollee's software and the settings will be erased, and asks for confirmation.
5. The watch enters update mode and the bootloader writes the BLE91 kernel.

Code: [`app/lib/kernel/stock_ollee.dart`](../app/lib/kernel/stock_ollee.dart), [`ota_uploader.dart`](../app/lib/kernel/ota_uploader.dart).

## Updates

Each kernel version comes with a **ticket** of 112 bytes. The ticket contains the board version, build time, size and SHA-256 hash of the software, and is signed with the BLE91 key (Ed25519).

1. The app checks the software and the ticket on the phone. It does not send a file that does not match.
2. The app sends only the ticket to the watch.
3. The running kernel checks the ticket: length, format, board version, time, size and signature. It accepts only a version newer than itself.
4. If the ticket is valid, the watch enters update mode and the app uploads the software.
5. When the watch starts, the app checks that the expected version is running.

An update erases only the 128 KB kernel area. Modes, settings and pairings are kept.

The app keeps the last three working versions. If an upload stops halfway, the watch waits with `bOOt` until the software is installed again.

Code: [`core/ticket.c`](../watch/firmware/src/core/ticket.c), [`app/lib/kernel/updater.dart`](../app/lib/kernel/updater.dart).

### App updates

New watch software travels inside the app, so only the app is downloaded from GitHub. Each release contains the APK and a small file, `ble91-update.json`, with the version, file name, size and SHA-256 hash. The file is signed with the BLE91 key (Ed25519).

1. The app reads `ble91-update.json` from the latest release, at most once a day or when the user taps **Check again**.
2. It checks the signature and offers only a version newer than itself.
3. When the user taps **Download**, it downloads the APK and compares the size and hash. It deletes a file that does not match.
4. Android asks the user to confirm. Android rejects an APK that is not signed with the same key as the installed app.

On a Mac, the app opens the download page instead. On an iPhone, it only reports the new version.

Code: [`app/lib/app/app_update.dart`](../app/lib/app/app_update.dart), [`AppInstaller.kt`](../app/android/app/src/main/kotlin/ch/remaker/ble91/AppInstaller.kt), [`ota/sign.py`](../watch/ota/sign.py).

## Return to Ollee's software

- The app download includes the official software (00.01.11 for HW 01.05.00), unmodified. It belongs to Ollee. The app checks its hash against a signed ticket before it installs it.
- The file is not in this repository. If you build the app yourself, it reads the official software from the Ollee app on the same Android phone instead.
- BLE91 first deletes its own settings and pairings. Then the whole software area is erased and the official software is written.
- If the return stops halfway, the app offers to finish it while the watch shows `bOOt`. After an interrupted BLE91 update it does not offer this, because only the kernel area is erased then and the official software does not fit there.
- Ollee's own app can also install the latest official software on a watch that shows `bOOt`.

## Recovery

Three ways out keep faulty software from locking the watch. They run at startup, before the rest of the kernel:

- If a button is held while the battery is inserted, the watch goes to `bOOt`.
- If **L** and **A** are held together for 5 seconds, the watch goes to `bOOt`.
- If the software crashes 3 times in a row without 2 minutes of normal running in between, the watch goes to `bOOt` by itself.

Code: [`watch/firmware/src/startup.c`](../watch/firmware/src/startup.c).

## Pairing and connection

- Only a button on the watch opens pairing. It stays open for 2 minutes and allows one attempt.
- The 6-digit code appears only on the watch's display.
- Key exchange uses X25519, key derivation HKDF-SHA256 and encryption ChaCha20-Poly1305. Settings, modes and updates pass through this encrypted session.
- The watch remembers up to 4 devices.
- A device that is not paired gets answers only to the greeting, pairing, session start and **reading the owner card**. The card is open on purpose, so that whoever finds the watch can reach its owner.
- A connection that does not start a session is closed after 90 seconds. While pairing is open, a connection that makes no attempt is closed after 20 seconds.

Code: [`core/proto.h`](../watch/firmware/src/core/proto.h), [`core/linkguard.h`](../watch/firmware/src/core/linkguard.h), [`core/x25519.c`](../watch/firmware/src/core/x25519.c), [`core/kdf.c`](../watch/firmware/src/core/kdf.c), [`core/aead.c`](../watch/firmware/src/core/aead.c).

## How modes are isolated

The processor's memory protection unit (MPU) confines each mode to its own area, where it runs without privileges.

- A mode can read and run only its own 16 KB slot, and write only to its own 1 KB of memory.
- To ask the watch for anything, it can call only a fixed set of functions (`KApi`).
- The watch closes a mode that crashes or needs more than 3 seconds for one task. The watch and the other modes keep working.

Code: [`core/mpu.c`](../watch/firmware/src/core/mpu.c), [`core/modptr.c`](../watch/firmware/src/core/modptr.c), [`core/modapi.h`](../watch/firmware/src/core/modapi.h), [`svc.c`](../watch/firmware/src/svc.c).

## Modes by other authors

BLE91's own modes are signed with the BLE91 key. Other authors sign with their own keys.

1. The app first sends only the signature ticket.
2. The watch checks the signature and shows the author's fingerprint of 12 characters.
3. If the user presses **A** on the watch, the app sends the mode and the watch installs it. **L**, or 30 seconds without an answer, cancels.

A press on **A** in the first second does not count. After **L**, the watch refuses new requests for 1 minute.

These modes have extra limits. They cannot broadcast over Bluetooth, can store at most 256 bytes on the watch and cannot write often. They cannot reach the 2FA keys, the Home Assistant key or the data of other modes.

Code: [`core/approve.c`](../watch/firmware/src/core/approve.c), [`core/upgate.c`](../watch/firmware/src/core/upgate.c), [`core/modlimit.c`](../watch/firmware/src/core/modlimit.c).

## Home Assistant signals

The `HA` mode sends each press as an encrypted BTHome v2 broadcast (AES-CCM). It needs no connection, so the protections of a paired session do not apply.

- Every broadcast has a higher counter than the one before. Home Assistant rejects a lower counter.
- About 6 seconds after a press, the watch sends a closing broadcast without a button. The recording of the last press then has a lower counter too.
- Home Assistant keeps the last counter. It forgets it when it restarts, and a prepared attacker can also make it drop the check. The watch cannot prevent either, so the buttons are not suitable for door locks or alarms.

Code: [`modules/ha/ha.c`](../watch/modules/ha/ha.c), [`modules/ha/bthome.c`](../watch/modules/ha/bthome.c).

## App and privacy

- There is no account, no server and no tracking.
- The app uses the internet for the web requests the user has entered and for the check for a new app version. The user can turn the daily check off.
- Pairing keys are stored in the app's private folder and are left out of backups.
- 2FA keys are not kept on the phone and cannot be read back from the watch. The watch stores them unencrypted, so anyone who loses a watch should renew those accounts.

## What is not in this repository

- Ollee's firmware, bootloader or app, or any part taken from them. Only the app download includes the official watch software, for the way back
- BLE91's private signing key
- A tool that modifies the official software
