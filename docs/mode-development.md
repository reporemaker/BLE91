# BLE91 mode development

This guide shows how to write your own mode for a BLE91 watch and share it with others. You need to know C and how to use a command line. You do not need to know the BLE91 project.

<!-- contents -->
## Contents

- [Part 1: Your first mode](#part-1-your-first-mode)
  - [What a mode consists of](#what-a-mode-consists-of)
  - [Step 1: Prepare your computer (once)](#step-1-prepare-your-computer-once)
  - [Step 2: Create the folder](#step-2-create-the-folder)
  - [Step 3: Write `manifest.json`](#step-3-write-manifestjson)
  - [Step 4: Write the C code](#step-4-write-the-c-code)
  - [Step 5: Build](#step-5-build)
  - [Step 6: Sign and verify](#step-6-sign-and-verify)
  - [Step 7: Install it from the app](#step-7-install-it-from-the-app)
  - [Step 8: Try the settings](#step-8-try-the-settings)
  - [Step 9: Publish an update](#step-9-publish-an-update)
- [Part 2: Reference](#part-2-reference)
  - [1. Terms](#1-terms)
  - [2. Security model](#2-security-model)
  - [3. Tools](#3-tools)
  - [4. Author key](#4-author-key)
  - [5. Folder structure](#5-folder-structure)
  - [6. Manifest](#6-manifest)
  - [7. C code](#7-c-code)
  - [8. Settings](#8-settings)
  - [9. Building](#9-building)
  - [10. Signing](#10-signing)
  - [11. Verifying](#11-verifying)
  - [12. Publishing your fingerprint](#12-publishing-your-fingerprint)
  - [13. Distributing](#13-distributing)
  - [14. What the user sees](#14-what-the-user-sees)
  - [15. Joining the BLE91 app](#15-joining-the-ble91-app)
  - [16. Troubleshooting](#16-troubleshooting)
  - [17. Full example and KApi](#17-full-example-and-kapi)
<!-- /contents -->

Before you start:

- All paths are relative to the root of the BLE91 repository. In commands, `$BLE91` stands for its folder on your computer.
- The tools print their messages in Turkish for now. This guide shows them as they appear and explains them in English.
- The commands in [part 2](#part-2-reference) were run with the example mode `garaj` ("garage") in [`watch/modules/test/fixtures/garaj/`](../watch/modules/test/fixtures/garaj/). Sizes, hashes and version lines can differ on your computer.
- The fingerprint in the examples belongs to a **test key** that was deleted afterwards. It is nobody's real key.

# Part 1: Your first mode

You will write **Tally**, a mode that counts: **A** adds to the number and **A long** resets it. If you see a word you do not know, look it up in [section 1](#1-terms).

## What a mode consists of

A mode is a folder with two files. `manifest.json` holds its identity and all its texts. The `.c` file holds only its behaviour. The C code contains no author name, description or translated text.

| Part | Where you write it | Where the user sees it |
|---|---|---|
| **Author** | Your author key (signature) and `author` in `manifest.json` | "Author name" in the app; fingerprint on the watch and in the app |
| **Name** | `name` in `manifest.json`, in up to three languages | In the list of modes, for example `*Garage` |
| **Page in the app** | `about` (short description) and `keys` (buttons) in `manifest.json` | On the review page before installation, and on the mode's page afterwards |
| **Screen on the watch** | Your C code, in the event `MOD_EV_DRAW` | On the display, 10 characters |
| **Function** | Your C code, `mod_main` | On the watch: buttons, counters, timer, saved values |

The build tool combines both files, and the signing tool makes a single `.romod` file. That file is all you give to the user.

BLE91's own modes (`PL`, `2F`, `Ht`, `HA`, `8`) are signed with the BLE91 key. You sign yours with **your own key**. The watch installs your mode only after the user has seen your fingerprint on the watch and confirmed it.

## Step 1: Prepare your computer (once)

You need a Mac, Python 3.10 or later, and a copy of the BLE91 repository. Set the folder and install the compiler:

```sh
export BLE91=~/ble91
"$BLE91/watch/scripts/setup-toolchain.sh"
```

Then create your author key. You do this once and use the same key for all your modes:

```sh
python3 "$BLE91/watch/ota/sign.py" author-keygen ~/.ble91/yazar.key
```

The tool confirms that it created the key and prints your fingerprint ("Parmak izi"):

```text
Yazar anahtarı üretildi: ... (yalnız sen okuyabilirsin; yedeğini al)
Parmak izi: 665Gh2 C63h3H
```

Two rules for the key:

- **Never give the key file to anyone.** Do not put it in your repository, an e-mail or the cloud. Keep an offline backup. If you lose it, you can no longer sign updates for your mode.
- **Publish your fingerprint**, for example on the GitHub page of your mode. Users compare it with the one on the watch.

## Step 2: Create the folder

The name of the folder becomes the name of the file:

```text
sayac/
  manifest.json
  sayac.c
```

## Step 3: Write `manifest.json`

This file contains everything the app shows about your mode:

```json
{
  "manifest": 1,
  "uid": "0x53594331",
  "label": "SY",
  "slot": 13,
  "flags": 0,
  "name": {"en": "Tally", "tr": "Sayaç", "de": "Zähler"},
  "author": "emekulas",
  "github": "emekulas",
  "version": "1.0.0",
  "about": {
    "en": "Counts anything: A adds, A long resets.",
    "tr": "Her şeyi sayar: A ekler, A uzun sıfırlar.",
    "de": "Zählt alles: A zählt hoch, A lang setzt zurück."
  },
  "keys": [
    {"key": "A", "text": {"en": "Add", "tr": "Ekle", "de": "Plus"}},
    {"key": "A_LONG", "text": {"en": "Reset", "tr": "Sıfırla", "de": "Zurücksetzen"}}
  ],
  "min_kernel": "0.9.0",
  "settings": [
    {"id": 1, "type": "bool", "label": {"en": "Beep", "tr": "Bip", "de": "Piepton"},
     "default": true},
    {"id": 2, "type": "int", "label": {"en": "Step", "tr": "Adım", "de": "Schritt"},
     "min": 1, "max": 10, "step": 1, "default": 1}
  ]
}
```

For your own mode, change `uid`, `label`, `name`, `author` and the texts. Leave `flags` at `0` unless the mode must run in the background. Texts need English (`en`); Turkish (`tr`) and German (`de`) are optional. [Section 6](#6-manifest) describes every field, and [section 6.7](#67-choose-a-uid) shows how to choose a `uid`.

## Step 4: Write the C code

All the code is one function, `mod_main`. The watch sends **events** to it (mode opened, button pressed, draw the screen), and the mode answers each one. [Section 7](#7-c-code) lists all events, buttons and functions.

```c
/* Tally: A adds, A long resets. Name, author, description, buttons and the
   settings schema are in manifest.json; this file holds only the behaviour. */
#include "modapi.h"
#include "settings.h"

static int count;                 /* the number shown */
static int beepOn, step;          /* settings from the app */

static void load(const KApi *k)
{
    beepOn = mod_setting_bool(k, 1, 1);         /* id 1, default on */
    step   = mod_setting_int(k, 2, 1, 1, 10);   /* id 2, default 1, 1..10 */
}

__attribute__((section(".text.mod_main")))
int mod_main(const KApi *k, int ev, void *arg)
{
    switch (ev)
    {
    case MOD_EV_INIT:                           /* the mode has started */
        load(k);
        return 1;
    case MOD_EV_CONFIG:                         /* the app changed a setting */
        load(k);
        k->redraw();
        return 1;
    case MOD_EV_KEY:                            /* a button was pressed */
    {
        int key = (int) (intptr_t) arg;
        if (key == MOD_KEY_A)
        {
            count = (count + step) % 10000;
            if (beepOn) k->beep(30);
        }
        else if (key == MOD_KEY_A_LONG) count = 0;
        else return 0;                          /* a button this mode does not use */
        k->redraw();
        return 1;
    }
    case MOD_EV_DRAW:                           /* draw the screen */
    {
        ModDraw *d = arg;
        d->text[0] = 'S'; d->text[1] = 'Y';
        int n = count;
        for (int i = 9; i >= 6; i--) { d->text[i] = (char) ('0' + n % 10); n /= 10; }
        return 1;
    }
    }
    return 0;                                   /* an event it does not know */
}
```

The display has room for 10 characters, numbered 0 to 9. When the mode has counted to 12, it shows:

```text
SY    0012
```

Three rules to remember:

- Return `1` for an event you use and `0` for one you do not know.
- Variables such as `count` live in memory and are lost when the watch restarts. To keep a value, use `k->set` and `k->get` with keys 0 to 5.
- The build treats every compiler warning as an error.

## Step 5: Build

Run this in the folder that contains the folder of your mode:

```sh
python3 "$BLE91/watch/modules/build.py" --author sayac --out cikti
```

If all is well, the tool reports the size of the mode and of its manifest:

```text
sayac: yazar modülü, tercih yuvası 13 (SY), API 2, 1208 bayt / 16384, uid 0x53594331 ...
  manifest: 712 / 2048 bayt; ad en: Tally, tr: Sayaç, de: Zähler; yazar emekulas
```

If you see an error, look it up in [section 9.2](#92-error-messages).

## Step 6: Sign and verify

Sign the mode with your key:

```sh
python3 "$BLE91/watch/ota/sign.py" sign-module-open cikti/sayac.rom --key ~/.ble91/yazar.key
```

Then verify the result:

```sh
python3 "$BLE91/watch/ota/sign.py" verify-module cikti/sayac.romod
```

The output says that the ticket matches the image, and shows your fingerprint and the name of the mode:

```text
Açık modül bileti bu görüntüye uyuyor. Yazar parmak izi: ...
Mod bilgisi (manifest):
  Mod adı (tr): Sayaç
```

Give the user only `cikti/sayac.romod`. If a single byte of this file changes, the watch does not install it.

## Step 7: Install it from the app

With the watch connected, in the BLE91 app:

1. Open **Faces**, **Modes**. At the bottom of the list, tap **Add mode from file** and choose the `.romod` file.
2. The review page shows your description, the buttons, the author details and the fingerprint. Nothing has been sent to the watch yet. Tap **Continue**.
3. Choose **Main menu** or **Second menu**. The mode goes to the end of that menu.
4. Compare the fingerprint on the watch with your own. Press **A** within 30 seconds to accept it, or **L** to refuse.
5. The app sends the mode and the watch installs it.

The mode now appears in the list as `*Tally`. The star means "by another author". [Section 14](#14-what-the-user-sees) describes these pages in detail.

## Step 8: Try the settings

The app draws a settings page from the `settings` part of your manifest. Your code does not draw this page.

| Type | In the app | Read it in C with |
|---|---|---|
| `bool` | Off / On buttons | `mod_setting_bool(k, id, default)` |
| `int` | Value with − / + buttons | `mod_setting_int(k, id, default, min, max)` |
| `choice` | 2 to 4 options: buttons. 5 or 6 options: a list | `mod_setting_choice(k, id, default, count)` |

Open the page of the mode, tap **Settings** and change the step. After 2 seconds the app writes the change to the watch, the mode receives `MOD_EV_CONFIG` and reads its values again.

> [!WARNING]
> The watch stores settings **unencrypted**. Never ask the user for a password, key or other secret. [Section 8](#8-settings) lists all rules.

## Step 9: Publish an update

1. Raise `version` in `manifest.json`, for example from `1.0.0` to `1.0.1`.
2. Build again and sign with **the same author key**.
3. Do not change `uid`.
4. The user adds the new file in the same way and confirms it on the watch again. The app does not ask for a menu. The place and the data of the mode are kept.

If you changed a mode by someone else, sign it with your own key and choose a **new `uid`**.

Two complete examples are in the repository:

- [`watch/modules/test/fixtures/garaj/`](../watch/modules/test/fixtures/garaj/): a mode with three settings (bool, int, choice)
- [`author-modes/emekulas/pomodoro/`](../author-modes/emekulas/pomodoro/): a larger mode with four settings that keeps counting in the background

[Back to contents](#contents)

# Part 2: Reference

The sections follow the same order as the steps: terms and security first, then key, manifest, code, settings, build, signing and distribution.

## 1. Terms

| Term | Meaning |
|---|---|
| Mode | A small program added to the watch's menus, with its own screen and buttons. The watch's own faces (clock, `AL`, `ST`, `CN`, `00`) are not modes |
| Kernel | The watch's own software. It runs the modes and protects the watch. Its version looks like `0.9.0` |
| Foreign mode | A mode that BLE91 did not sign. To the watch, your mode is a foreign mode |
| Manifest | The file `manifest.json`: identity, name, author, description, buttons and settings of the mode |
| `uid` | The permanent ID number of a mode (32 bits). Different for each mode, never changed by an update |
| Slot | The place where the watch stores a mode. There are 16 slots (0..15) of 16 KB each |
| `label` | The two-character short name of the mode, such as `GA` |
| Flag (`flags`) | Extra behaviour the mode asks for: running in the background, or getting a button the moment it is pressed |
| Image (`.rom`) | The built mode without a signature. It contains the code and the manifest |
| Author key | Your signature: a secret file on your computer, created once |
| Ticket | The 144 bytes the signing tool adds to the image: its hash (SHA-256), your public key and the time of signing, signed with your key |
| `.romod` | Ticket + image: the signed mode file you give to the user |
| Public key | The half of your author key that anyone may see. It is part of the ticket |
| Fingerprint | The short ID of your public key: 12 characters. The watch shows it before installing |
| Full fingerprint | The SHA-256 hash of your public key: 64 hexadecimal digits. The app shows it when a mode is added from a file |
| SHA-256 | A method that turns a file into a hash of fixed length. If the file changes, the hash changes |
| KApi | The table of functions the kernel gives to a mode (`k->beep`, `k->get`, …). A mode reaches the watch only through it |
| Event | A message from the kernel to the mode: started, button pressed, draw the screen, a second has passed. All events arrive in `mod_main` |
| RAM window | The 1 KB of memory a mode can use for its variables and its stack |
| Stack | Memory for local variables of functions. It is part of the RAM window |
| `.data`, `.bss` | Where variables with a starting value (`.data`) and variables starting at zero (`.bss`) are stored |
| MPU | Memory protection unit: hardware that stops a mode at once when it touches memory outside its own area |
| Watchdog | A hardware timer that restarts the watch if it hangs (about 5 s) |
| Storage | Memory that survives a restart (flash). A mode writes to it with `k->set` |
| Storage key | The number of an entry in the storage (0..6). It has nothing to do with the author key |
| Quota | The most storage a mode can use: 256 bytes |
| Write limit | How often a mode can write to the storage: 8 times in a row, then once every 10 minutes |
| Not blamed | The mode gets an error value but is not closed |
| Language object | A text in several languages: `{"en": ..., "tr": ..., "de": ...}` |
| Character set | The list of characters allowed in a field. Any other character is rejected |
| Schema | The `settings` part of the manifest. The app draws the settings page from it |
| Review page | The page the user sees in the app before installing. Nothing has been sent to the watch yet |
| Bundled mode | A foreign mode that comes inside the BLE91 app, so the user needs no file |

[Back to contents](#contents)

## 2. Security model

When users install your mode, they trust the watch, not you. The watch therefore applies these rules to every foreign mode:

- **Isolation**: a mode sees only its own 16 KB slot (to read and run) and its own 1 KB RAM window. It reaches everything else only through `KApi`. The hardware (MPU) closes a mode that touches anything outside.
- **Confirmation on the watch**: every foreign mode needs it, for the first installation and for every update. The watch shows the author's fingerprint on two pages. A short press on **A** installs the mode. A short press on **L**, or 30 seconds, cancels. After **L**, the watch accepts no foreign mode for 60 seconds.
- **Time limit**: the watch closes a mode that needs more than 3 seconds for one event. The watchdog stops a mode that never returns after about 5 s. The watch restarts once and closes that mode. Other modes keep running.
- **Storage quota and write limit**: your mode can store at most 256 bytes, and all foreign modes together 768 bytes. It can write 8 times in a row, then once every 10 minutes. The watch closes a mode that writes more often ([section 7.6](#76-storage-get-and-set)).
- **No Bluetooth broadcasts**: `adv` always returns 0 in a foreign mode.
- **No secrets**: 2FA accounts, the Home Assistant key and the owner card go only to BLE91's own modes. KApi has no path to them. The BLE91 app sends no data to foreign modes today.
- **Slot ownership**: only the author who installed a slot can update it, with the same key and the same `uid`. You cannot read the data of other modes, and they cannot read yours.
- **Reserved names**: `uid` 0 and `0x4239xxxx` belong to BLE91's modes. An author name cannot be "BLE91" or look like it ([section 6.5](#65-author-name-and-ble91)).

[Back to contents](#contents)

## 3. Tools

To build and sign a mode you need:

- **A copy of the BLE91 repository.**
- **Python 3.10 or later.** The tools use only the standard library. The output in this guide comes from Python 3.15.
- **The compiler `arm-none-eabi-gcc`.** The setup script downloads xPack GCC to `watch/toolchain/` without `sudo`. It does not use the Homebrew package, which lacks newlib. The script also creates a Python environment in `watch/ota/.venv` for `probe.py`, which connects to the watch over Bluetooth. You do not need that to write a mode.

```sh
export BLE91=~/ble91                      # use the path of your copy
"$BLE91/watch/scripts/setup-toolchain.sh"
```

`make -C "$BLE91/watch" setup` runs the same script.

The build tool looks for the compiler in this order:

1. the environment variable `ARM_GCC`
2. `arm-none-eabi-gcc` in `PATH`
3. xPack in `$BLE91/watch/toolchain/`

A different `arm-none-eabi-gcc` in your `PATH` is therefore used first. The output in this guide comes from xPack 15.2.1. If another compiler causes problems, point to xPack:

```sh
export ARM_GCC="$BLE91/watch/toolchain/xpack-arm-none-eabi-gcc-15.2.1-1.1/bin/arm-none-eabi-gcc"
```

Run all commands from your own working folder, which also contains the folder of your mode. You can start from the example:

```sh
mkdir -p ~/modlarim && cd ~/modlarim
cp -R "$BLE91/watch/modules/test/fixtures/garaj" garaj
```

[Back to contents](#contents)

## 4. Author key

The author key is your signature. With it, the watch knows that a mode and its updates come from you. Create it once and use it for all modes and all versions.

```sh
python3 "$BLE91/watch/ota/sign.py" author-keygen yazar.key
```

The output shows the path, the fingerprint and the full fingerprint ("Tam parmak izi"):

```text
Yazar anahtarı üretildi: yazar.key (yalnız sen okuyabilirsin; yedeğini al)
Parmak izi: 665Gh2 C63h3H
Tam parmak izi: 665b d296 3d3c 182f fd6e 7815 1e47 3f8e 0723 1558 b937 dfcf 45e3 3fb2 8e15 3fbc
```

- The **fingerprint** (12 characters) is the short form on the watch. The **full fingerprint** is the SHA-256 hash of your public key, in 16 groups of four digits. The app shows both when a mode is added from a file. Publish both ([section 12](#12-publishing-your-fingerprint)).
- Only you can read the file (permission 0600). It contains the 32-byte private key in hexadecimal.
- The tool never overwrites an existing file. It then says "Dosya zaten var, dokunulmadı" (the file exists and was not touched).
- **Store it safely and back it up.** Keep it out of your repository, e-mail and the cloud. Have an offline backup, such as an encrypted USB drive.
- In these examples the key is in the working folder to keep commands short. Keep your own key elsewhere, such as `~/.ble91/yazar.key`, and pass that path with `--key`.
- **If you lose it**, you can no longer sign updates for the same mode. The watch updates a slot only with the key that installed it. Users must remove the old mode, lose its data and install the new one. You also have to publish your new fingerprint.
- **If someone steals it**, they can sign updates in your name, and the watch shows your fingerprint for them. Announce it at once and switch to a new key.
- The tool does not accept the BLE91 kernel's own signing key as an author key.

[Back to contents](#contents)

## 5. Folder structure

A mode is a folder with its manifest and its code:

```text
garaj/
  manifest.json     identity, name, author, description, buttons, settings
  garaj.c           code (all *.c files in the folder are built)
```

- The name of the folder becomes the name of the output: `garaj` gives `garaj.rom` and `garaj.romod`.
- The code gets the kernel interface only through `#include "modapi.h"`. The build tool already knows the path.
- There is no C library. `memset` and `memcpy` come from the SDK (`sdk/lib.c`).
- The build uses `-Wall -Wextra -Werror`, so every warning is an error.
- A mode without `manifest.json` still builds (the old way), but the app then shows no name, description or buttons. Always write a manifest for new modes.

[Back to contents](#contents)

## 6. Manifest

`manifest.json` is the only source for everything the app shows about your mode. The build tool checks it and embeds it in the image. The app reads it from there after checking the signature, so nobody can change the name in the file without breaking the signature.

This is the manifest of the example without its `settings` part. The complete file is in [section 17](#17-full-example-and-kapi).

```json
{
  "manifest": 1,
  "uid": "0x47415241",
  "label": "GA",
  "slot": 9,
  "flags": 0,
  "name": {"en": "Garage", "tr": "Garaj", "de": "Garage"},
  "author": "Ornek Yazar",
  "github": "ornek-yazar",
  "version": "1.0.0",
  "about": { "en": "Counts garage door openings. ...", "tr": "...", "de": "..." },
  "keys": [
    {"key": "A", "text": {"en": "Open or close", "tr": "Aç ya da kapat", "de": "Öffnen/schließen"}}
  ],
  "min_kernel": "0.9.0"
}
```

### 6.1 Fields

| Field | Required | Rule | In the app |
|---|---|---|---|
| `manifest` | yes | the integer `1` | With any other value, the manifest is ignored |
| `uid` | yes | 32-bit number, or hexadecimal text such as `"0x47415241"`. Not 0 or `0x4239xxxx` | Not shown. Permanent identity ([6.7](#67-choose-a-uid)) |
| `label` | yes | exactly two printable ASCII characters | Shown as `*GA` if the name cannot be read |
| `slot` | yes | 5..15 | Not shown. Your preferred slot; the app chooses the real one |
| `flags` | yes | 0..255 | Not shown. `MOD_F_BACKGROUND` = 1, `MOD_F_PRESS` = 2 ([6.8](#68-slot-and-flags)) |
| `name` | yes | language object, 1..16 characters each, set for names | In the list and as the page title: `*Garage` |
| `author` | yes | 1..18 characters, set for authors, not reserved | "Author name" |
| `github` | no | 1..39 characters: letters, digits, single hyphens; no hyphen at the start or end | "GitHub name", as plain text without a link |
| `version` | no | 1..12 characters: letters, digits, `.` `+` `-` | "Version", for display only |
| `about` | no (yes for bundled modes) | language object, 1..200 characters each, set for texts | At the top of the page, below the title |
| `keys` | no | up to 6 rows; `key` is `A`, `L`, `A_LONG` or `L_LONG`; `text` is a language object, 1..24 characters | "What it does on the watch" |
| `min_kernel` | no | version such as `0.9.0` | Stored. The app does not show a warning based on it today |
| `settings` | no | schema ([section 8](#8-settings)) | **Settings** row and settings page |

General rules:

- A language object always needs `"en"`. `"tr"` and `"de"` are optional. Any other language code is an error.
- The app shows the text in its own language, or `"en"` if that is missing. It does not translate your text.
- A text cannot be empty, and cannot start or end with a space.
- Writing the same key twice is an error.
- The manifest can have at most 2048 bytes in its canonical form (sorted keys, no spaces, Unicode NFC). The example has 1277.
- The build tool embeds unknown top-level fields, such as `"homepage"`, without checking them, and the app ignores them. This leaves room for future fields. You do not need to add your own.

### 6.2 Why you should write `about` and `keys`

Before installing, the user sees a review page with the name, your `about` text, your `keys` rows, and the fingerprints with the author details. This is where they learn what the mode does.

- Without `about`, the page says "The author has not added a description for this mode." and the build tool warns you.
- Without `keys`, the section "What it does on the watch" does not appear.
- One or two sentences of about 120 characters are enough for `about`. Tell the user what the mode is for.

### 6.3 Character sets

Each set lists what is allowed; every other character is rejected. No set allows characters that change the text direction, invisible or control characters, emoji or combining marks. Length is counted in Unicode code points.

| Set | Allowed |
|---|---|
| **Author** (`author`) | ASCII letters and digits, `.` `_` `-` and single spaces, but not at the start or end. "Ayse Kaya" works, "Ayşe Kaya" does not |
| **Name** (`name`) | ASCII letters and digits, spaces, Turkish letters (ç ğ ı ö ş ü Ç Ğ İ Ö Ş Ü), German letters (ä ö ü ß Ä Ö Ü), `-` `.` `'`. At least one letter or digit. No space at the start or end, no double spaces |
| **Text** (`about`, `keys`, labels of settings) | The set for names, plus `,` `;` `:` `!` `?` `(` `)` `/` `%` `+` `"` `°` |

### 6.4 The app adds the star

The app puts a star before the names of modes by other authors, such as `*Garage`, and adds one footnote below the list. A screen reader says "Mode added from a file: Garage". The build tool rejects a name that starts with a star.

### 6.5 Author name and "BLE91"

**You write the author name yourself and nobody checks it.** The app tells the user so: "The name is written by the author and is not checked. The fingerprint is what you can trust." Two rules protect the user.

**Rule 1: the name "BLE91" is reserved.** A file is not installed if its author name is "BLE91", looks like it, or contains it at the start of a word. The check works like this:

- It ignores upper and lower case.
- It removes spaces, `.` `_` `-` and invisible characters.
- It treats similar characters as one: `1 i l |` as l, `0 o` as o, `9 g q` as g, `6 8 b` as b, `3 e` as e, `5 s` as s, `rn` as m, `vv` as w.

| Rejected | Accepted |
|---|---|
| `BLE91`, `ble91`, `BLEg1`, `BLEq1`, `6LE91`, `8LE9l` | `Noble Girl` |
| `ble 91`, `b.l.e.9.1`, `B` + invisible space + `LE91` | `Table Glass` |
| `ble91fan`, `BLE91 Team`, `TheBLE91`, `Ayse_BLE91` | `Cable91`, `Marble91`, `Blue9` |

"Cable91" contains "ble91", but not at the start of a word, so it is accepted. In "TheBLE91", the change from a small to a capital letter counts as a new word, so it is rejected. The build tool, the signing tool and the app apply the same rule. The app says: "This file uses the name BLE91; it will not be installed."

**Rule 2: a name belongs to a key.** The app learns an author at the first installation and remembers the name together with the key. Later, the review page says:

| Situation | What the app says |
|---|---|
| Known key, same name | "You have installed a mode by this author before." |
| Known key, new name | "This author's name has changed: {new} instead of {old}." |
| New key, but the name (or a similar one) belongs to another key | "Warning: you have installed a different fingerprint under the name {name} before." |
| Same `uid`, different key | "Warning: the author of this mode has changed." |
| New key, new name | "New author. Compare the fingerprint with the one the author published." |

The app also learns authors from the watch. If you installed a mode with another phone or a Mac, this device knows its author too, but remembers only the author label.

### 6.6 `label`: two characters

The app uses `label` (`*GA`) only if the manifest is missing or cannot be read. What appears on the watch is up to your code ([section 7.4](#74-draw-the-screen-mod_ev_draw)). The example also draws `GA` at the top left.

### 6.7 Choose a `uid`

`uid` is the permanent identity of your mode. The watch recognises an update by `uid` and key, so choose it once and never change it. A random number avoids conflicts:

```sh
python3 -c 'import secrets; print(f"0x{secrets.randbits(32):08X}")'
```

```text
0x9F0B7749
```

If the result is 0 or starts with `0x4239`, run the command again.

### 6.8 `slot` and `flags`

`slot` is only a preference between 5 and 15. Slots 0 to 4 are preferred by BLE91's own modes. The app uses your preferred slot if it is free, or else the first free one.

`flags` has two bits. Write `0` if you need neither:

| Value | Name | Effect |
|---|---|---|
| `1` | `MOD_F_BACKGROUND` | The mode is called every second, even while it is not on screen |
| `2` | `MOD_F_PRESS` | **A** and **L** arrive the moment they are pressed |

[Back to contents](#contents)

## 7. C code

This section describes how your code runs: entry point, events, buttons, display, timer, storage and memory limits. The complete interface is in [`watch/firmware/src/core/modapi.h`](../watch/firmware/src/core/modapi.h), and [section 17.3](#173-kapi) has a summary.

### 7.1 Entry point

A mode has one entry function, `mod_main`:

```c
#include "modapi.h"

__attribute__((section(".text.mod_main")))
int mod_main(const KApi *k, int ev, void *arg)
{
    if (ev == MOD_EV_INIT)
        return 1;
    /* ... */
    return 0;
}
```

The kernel calls it for every event. `k` holds the kernel's functions, `ev` is the type of event, and `arg` depends on the event. The call always comes from the main loop of the watch, never from an interrupt.

### 7.2 Events

| Event | When | `arg` |
|---|---|---|
| `MOD_EV_INIT` | Once at startup or after installation. `.data` and `.bss` are ready | none |
| `MOD_EV_SHOW` / `MOD_EV_HIDE` | The mode's screen appeared / disappeared | none |
| `MOD_EV_KEY` | A button on the mode's screen | `MOD_KEY_A`, `MOD_KEY_L`, `MOD_KEY_A_LONG`, `MOD_KEY_L_LONG` |
| `MOD_EV_SECOND` | Every second while on screen, or while in a menu with `MOD_F_BACKGROUND` | none |
| `MOD_EV_DRAW` | The screen is being drawn | `ModDraw *` |
| `MOD_EV_TIMER` | The time set with `k->timer` is over | none |
| `MOD_EV_PHONE` | Data from the phone | `ModPhone *`. The app sends nothing to foreign modes today |
| `MOD_EV_CONFIG` | The app wrote a setting of this mode ([section 8](#8-settings)) | none |

Return 0 for events you do not know. New events can then be added later without breaking older modes.

### 7.3 Buttons

- On its own screen, a mode receives **A**, **L**, **A long** and **L long**.
- **M** and **M long** belong to the kernel, which uses them to change screens and menus. **L** + **A** for 5 seconds (recovery) and **M** + **L** (steady light) never reach a mode.
- After each button, the screen is drawn again.
- Short presses arrive when the button is released. With `MOD_F_PRESS` they arrive when it is pressed.

### 7.4 Draw the screen: `MOD_EV_DRAW`

```c
typedef struct { char text[11]; uint8_t colon; } ModDraw;
```

The kernel fills `text` with spaces. You write the 10 characters:

| `text[0..1]` | `text[2..3]` | `text[4..9]` |
|---|---|---|
| top left (where the clock shows the weekday) | top right (where it shows the date) | main line, 6 digits |

If `colon` is not 0, the colon is lit. Characters outside printable ASCII appear as spaces.

The display has seven segments per digit and cannot show every letter:

- In digits 1 and 3 of the main line, the top and bottom segments always light together. These two digits cannot show 7 and some letters (A, b, L, P, F, t, Y, d).
- In the second position at the top left, some letters look alike.
- The watch never uses a small `a`.

Choose your texts with this in mind and check them on a watch. The example shows "CLOSEd" and "OPEn"; those words are only for testing.

### 7.5 Timer

`k->timer(ms)` sends one `MOD_EV_TIMER` after at most 10000 ms. A new timer replaces the old one. For longer times, count `MOD_EV_SECOND`.

A new mode starts outside both menus until the app puts it in one. There it gets no seconds, buttons, drawing or timer, and a timer set in the first `MOD_EV_INIT` is ignored. Set the timer later, for example in `MOD_EV_SHOW` or the first `MOD_EV_SECOND`.

### 7.6 Storage: `get` and `set`

```c
int (*get)(int key, void *v, int max);      /* length, or -1 */
int (*set)(int key, const void *v, int n);  /* 0 on success; n = 0 deletes */
```

- You have 7 storage keys, 0..6, with at most 60 bytes each.
- **Do not use key 6 for your own data.** It holds the settings from the app and is read-only for the mode: `k->set(6, …)` returns -1 and the mode is not blamed. Use keys 0..5.
- **Quota**: all entries of your mode together can take 256 bytes. Each entry needs 4 bytes plus its data, rounded up to a multiple of 8, so 60 bytes of data take 64. All foreign modes together can take 768 bytes. When the quota is full, `set` returns -1 and the mode is not blamed.
- **Write limit**: you can write 8 times in a row, then once every 10 minutes. If you try to write beyond that, **the watch closes the mode.**
- All foreign modes also share one limit: 16 writes in a row, then one every 10 minutes. When it is used up, `set` returns -1.
- Writing the same value again does not touch the flash and does not count.

Write only when the user changes something, not every second or on every button. Keep a value that changes often, such as a counter, in RAM and save it rarely.

### 7.7 Other functions

[Section 17.3](#173-kapi) describes all functions. `away` and `steps` were added later, so check `KAPI_HAS(k, away)` or `KAPI_HAS(k, steps)` before you call them.

### 7.8 Step count: `steps.h`

```c
#include "steps.h"
int today = mod_steps(k, MOD_STEPS_TODAY);   /* steps of the local day; starts at 0 at midnight */
int total = mod_steps(k, MOD_STEPS_TOTAL);   /* everything the kernel has counted (31 bits, wraps) */
```

- A result of `-1` means one of these: old kernel, step counter off, no motion sensor, or steps are not shared with foreign modes. Show `--`.
- To count the steps of one session, such as a walk, use the difference of `MOD_STEPS_TOTAL`. The session then stays correct past midnight.
- If the total goes down, the watch has lost its counter (battery change or update). Start the session again.
- The value comes from the kernel's cache, which is refreshed once a minute, or every second for 2 seconds after you ask. The call does not wait.
- Steps do not leave the watch. A foreign mode cannot broadcast, and the BLE91 app does not use what it sends.

### 7.9 Memory and stack

The 1 KB RAM window holds `.data`, `.bss` and the stack. The data of an event, such as `ModDraw` or up to 160 bytes from the phone, is copied to the top of the window. The stack grows below it. The build tool measures the worst case and writes no image if it does not fit. Therefore:

- Recursion and arrays of variable size (VLA, `alloca`) stop the build.
- Use small `static` variables of fixed size instead of large local arrays.
- Do not call your own functions through pointers. The tool cannot see those calls.

The real protection is on the watch: if the stack leaves the window, the watch closes the mode. The watch and other modes are not affected.

[Back to contents](#contents)

## 8. Settings

Your mode can have settings, such as a sound or a duration. You describe them in the manifest as a **schema**, not in code. The app adds a **Settings** row to the page of your mode, draws the settings page itself and writes the chosen values to the watch.

1. The user changes a value. The app collects changes and writes them together after 2 seconds, or when the user leaves the page.
2. The watch stores the values in **storage key 6** (`MOD_KEY_SETTINGS`) of your mode. A running mode then receives `MOD_EV_CONFIG` once. If the mode was stopped, it receives the event after its next `MOD_EV_INIT`.
3. The mode reads the values with `settings.h`.

Rules:

- **Key 6 is read-only for your mode.** Use keys 0..5 for your own data.
- Settings have their own write limit: 8 writes in a row for each mode, then one every 10 minutes. At the limit, the app says "The watch isn't writing right now; it will try again shortly." Your mode is not punished.
- The values count towards the 256-byte quota of your mode.
- Settings are stored **unencrypted**, and the app reads them back. There is no text field, and a mode **must not** ask the user for a password, key or other secret.

### 8.1 Schema

Write the schema in the `settings` part of the manifest:

```json
"settings": [
  {"id": 1, "type": "bool", "label": {"en": "Beep on open", "tr": "Açılınca bip"}, "default": true},
  {"id": 2, "type": "int", "label": {"en": "Auto close", "tr": "Otomatik kapanma"},
   "min": 0, "max": 600, "step": 30, "unit": {"en": "s", "tr": "sn"}, "default": 120},
  {"id": 3, "type": "choice", "label": {"en": "Display", "tr": "Ekran"},
   "options": [{"en": "Door", "tr": "Kapı"}, {"en": "Counter", "tr": "Sayaç"}], "default": 0}
]
```

| Type | Fields | Rule | Size |
|---|---|---|---|
| `bool` | `default` | `true` or `false` | 1 byte |
| `int` | `min`, `max`, `step`, `unit` (optional), `default` | -32768..32767; `min` < `max`; `step` > 0; `default` between `min` and `max`; `unit` is a language object of at most 6 characters | 2 bytes, signed |
| `choice` | `options`, `default` | 2..6 options, each a language object of at most 12 characters; `default` is the position, starting at 0 | 1 byte |

- A schema has at most 8 fields. `id` is 1..15 and used only once.
- `label` is a language object of at most 24 characters.
- Every field needs `default`.
- `"settings": []` is valid.
- The encoded settings can have at most 60 bytes. The build tool checks this. Even 8 `int` fields take only 25.
- `"type": "text"` and unknown types are errors: "yazı alanı yok (gizli veri riski)", which means "no text field (risk of secrets)".
- If the app finds a damaged settings part, it ignores only the settings. The name, description and buttons still appear.

### 8.2 Read the values: `settings.h`

Read the values in `MOD_EV_INIT` and `MOD_EV_CONFIG`, and keep them in your own variables:

```c
#include "settings.h"
static int beep, closing, view;

static void read_settings(const KApi *k)
{
    beep    = mod_setting_bool(k, 1, 1);            /* id 1, default true */
    closing = mod_setting_int(k, 2, 120, 0, 600);   /* id 2, default 120, min and max */
    view    = mod_setting_choice(k, 3, 0, 2);       /* id 3, default 0, 2 options */
}

/* in mod_main */
case MOD_EV_INIT:   read_settings(k); return 0;
case MOD_EV_CONFIG: read_settings(k); k->redraw(); return 0;
```

| Function | Returns |
|---|---|
| `mod_setting_bool(k, id, def)` | 0 or 1 |
| `mod_setting_int(k, id, def, min, max)` | The value, limited to min..max. Use the numbers from the manifest |
| `mod_setting_choice(k, id, def, n)` | The position of the option, 0..n-1 |
| `mod_setting(k, id, def)` | The raw value of any type |

Use the `default` from the manifest as `def`. A function returns `def` in these cases:

- The app has not written anything yet, or the user went back to the defaults.
- The stored values are damaged. **All** fields then return `def`.
- The field does not exist or has a different type.
- The kernel is too old.

You do not need the encoding, because the tools and the app handle it. For reference:

```text
[1 (format)] + for each field [id << 4 | type] + value
type 1 bool   (1 byte)
type 2 int    (2 bytes, signed, little endian)
type 3 choice (1 byte)
```

[`watch/modules/test/fixtures/garaj/`](../watch/modules/test/fixtures/garaj/) is a complete example that shows its three settings on the watch.

[Back to contents](#contents)

## 9. Building

The build tool turns the C code and the manifest into one unsigned image (`.rom`):

```sh
python3 "$BLE91/watch/modules/build.py" --author garaj --out cikti
```

```text
garaj: yazar modülü, tercih yuvası 9 (GA), API 2, 1616 bayt / 16384, uid 0x47415241, yığın 44 / 836 -> cikti/garaj.rom
  manifest: 1277 / 2048 bayt; ad en: Garage, tr: Garaj, de: Garage; yazar Ornek Yazar
  imzala: python3 ota/sign.py sign-module-open cikti/garaj.rom --key <yazar anahtarın>
```

The first line shows the preferred slot, the size and the `uid`. `yığın 44 / 836` means that the worst case needs 44 bytes of stack, and that 836 are free even when the phone sends the largest message. The last line suggests the signing command; its path is relative to `watch/`, so use `"$BLE91/watch/ota/sign.py"` from your own folder.

- `--author FOLDER` builds all `*.c` files in the folder. If there is a `manifest.json`, the identity comes from it and the manifest is embedded.
- `--out` is the output folder. The default is `$BLE91/watch/modules/build/author/`.
- The output is `garaj.rom` (unsigned image), plus `garaj.elf` and `garaj.ld` for debugging.
- Without a manifest, use `--label XY --uid 0x...`, and optionally `--slot` and `--flags`. If a manifest exists, these options must match it.

The tool also checks the image against the rules of the watch:

- It fits in 16 KB.
- `.data` and `.bss` fit in the RAM window and leave room for the stack.
- Absolute addresses point only inside the mode.
- The manifest block is in the right place.

### 9.1 Check only the manifest

```sh
python3 "$BLE91/watch/ota/modmanifest.py" garaj/manifest.json
```

```text
{"about":{"de":"Zählt, ...","en":"Counts garage door openings. ...","tr":"Garaj kapısının ..."},"author":"Ornek Yazar", ...}
geçerli: 1277 / 2048 bayt, blok 1288 bayt
```

The first line is the canonical JSON that will be embedded, shortened here. The second line starts with "geçerli" (valid).

### 9.2 Error messages

The tool prints these messages in Turkish. `...` stands for the path of the manifest. All of them were produced by real tests.

| Message | Cause and fix |
|---|---|
| `... (reserved): author: BLE91 adı ayrılmış; başka bir yazar adı seç` | The author name looks like BLE91 ([6.5](#65-author-name-and-ble91)). Choose another name |
| `... (author): author: 1..18 karakter: ASCII harf, rakam, . _ - ve tek boşluk` | The author name has a non-ASCII letter, a double space or more than 18 characters |
| `... (name): name.tr: 1..16 karakter: harf, rakam, boşluk, Türkçe ve Almanca harfler, - . '; ...` | The name starts with a star, has more than 16 characters or only punctuation |
| `... (name): name: "en" zorunlu` | `"en"` is missing |
| `... (about): about.en: 1..200 karakter, metin kümesi` | The description has an emoji or another character that is not allowed, or is too long |
| `... (keys): keys[3].key: A, L, A_LONG ya da L_LONG olmalı` | Unknown button. **M** belongs to the kernel |
| `... (identity): uid: 0 olamaz, 32 bite sığmalı, 0x4239xxxx bizim modüllere ayrılmış` | This `uid` is not allowed. Choose another |
| `... (identity): slot: 5..15 olmalı (0..4 bizim modüllerin tercih yuvaları)` | `slot` must be 5..15 |
| `... (identity): label: saatte görünen tam iki ASCII karakter olmalı` | `label` must have exactly two characters |
| `... (github): github: 1..39 karakter: harf, rakam, tek tire; başta ve sonda tire yok` | The GitHub name is not valid |
| `... (version_text): version: 1..12 karakter: harf, rakam, . + -` | `version` has a space or another character that is not allowed. `1.0.0-beta` works |
| `... (min_kernel): min_kernel: sürüm yazısı olmalı ...` | Write the version as `0.9.0` |
| `... (settings): settings[3].type: yazı alanı yok (gizli veri riski)` | There is no `text` type ([section 8](#8-settings)) |
| `... (settings): settings[1].default: min..max arası tam sayı olmalı` | `default` is outside the range |
| `... (json): author: anahtar iki kez yazılmış` | The same field is written twice |
| `uyarı: manifest.json'da about yok; ...` | Only a warning: `about` is missing |
| `--slot 10 manifest.json'daki 9 ile ayrışıyor; birini kaldır ya da eşitle` | An option contradicts the manifest. Remove it or make them equal |
| `yigin: manifest.json yok; --label XY ve --uid 0x... gerekli` | The folder has no manifest. Add one, or give `--label` and `--uid` |
| `kimlik geçersiz: uid: 0 olamaz, ...` | The `uid` given as an option is not allowed |
| `yigin: yığın en kötü yolda 948 bayt, telefon verisi geldiğinde kalan 856 bayt: mod_main > KApi` | Local variables need too much stack. Make them smaller or `static` |
| `buyukram: görüntü uygun değil: .data+.bss 900 bayt: yığına 288 bayt kalmıyor` | `static` variables leave no room for the stack. Make them smaller |
| `yığın denetimi: özyineleme: mod_main > ozyineleme/oz.c:say > ...; yığın sınırlanamaz` | Recursion is not allowed. Use a loop |
| `değişken boyutlu yığın (VLA/alloca): mod_main; yığın sınırlanamaz` | Arrays of variable size are not allowed. Use a fixed size |
| `arm-none-eabi-gcc bulunamadı (make setup)` | The compiler is not installed ([section 3](#3-tools)) |

Errors from the compiler itself appear unchanged and stop the build.

[Back to contents](#contents)

## 10. Signing

The signing tool adds a ticket, signed with your key, to the image. The result is the `.romod` file. The watch installs only signed files.

```sh
python3 "$BLE91/watch/ota/sign.py" sign-module-open cikti/garaj.rom --key yazar.key
```

The output shows both fingerprints and everything the app will read from the manifest. This is the first half:

```text
garaj.romod: açık modül, tercih yuvası 9, 1616 bayt, uid 0x47415241
Yazar parmak izi: 665Gh2 C63h3H (saatte aynısını gör, sonra kısa A)
Tam parmak izi: 665b d296 3d3c 182f fd6e 7815 1e47 3f8e 0723 1558 b937 dfcf 45e3 3fb2 8e15 3fbc
Mod bilgisi (manifest):
  Mod adı (en): Garage
  Mod adı (tr): Garaj
  Mod adı (de): Garage
  Yazar adı: Ornek Yazar
  GitHub adı: ornek-yazar
  Sürüm: 1.0.0
  Kimlik: uid 0x47415241, saatteki ad "GA", tercih yuvası 9, bayrak 0
  En düşük çekirdek: 0.9.0
```

The descriptions, the buttons and the settings follow.

- `cikti/garaj.romod` is the file for the user: 144 bytes of ticket plus the image (here 144 + 1616 = 1760 bytes). The tool also writes `garaj.rom.ticket`, which contains only the ticket.
- The ticket holds the SHA-256 hash of the image, your public key and **the time of signing**.
- The watch rejects a ticket older than the installed one. A "new version" is therefore one that was signed later.
- The tool checks the manifest again. If it is not valid, or the author name is reserved, it does not sign: "Manifest geçersiz, imzalanmadı".
- "manifest tek biçimde değil" means that the manifest is not in canonical form. Always create the image with `build.py --author` and do not edit it by hand.
- "Yazar anahtarı yok" means that the key file does not exist.

[Back to contents](#contents)

## 11. Verifying

Before you publish a file, check that it is signed correctly and what the app will show. You can inspect a file from someone else in the same way.

```sh
python3 "$BLE91/watch/ota/sign.py" verify-module cikti/garaj.romod
```

```text
Açık modül bileti bu görüntüye uyuyor. Yazar parmak izi: 665Gh2 C63h3H
Tam parmak izi: 665b d296 3d3c 182f fd6e 7815 1e47 3f8e 0723 1558 b937 dfcf 45e3 3fb2 8e15 3fbc
Mod bilgisi (manifest):
  Mod adı (en): Garage
  ...
```

- The first line confirms that the ticket matches the image. The rest is the same list as in [section 10](#10-signing).
- The tool reads the manifest with the same rules as the app. If a field is missing here, it is missing in the app.
- Compare both fingerprints with the ones you published.
- If a single byte has changed, the tool says `Uymuyor: bilet başka bir görüntü için` (the ticket belongs to a different image).
- The command needs a `.romod`, or a `.rom` with its `.rom.ticket` next to it. An unsigned `.rom` alone ends with a Python error today.

[Back to contents](#contents)

## 12. Publishing your fingerprint

The fingerprint is the only proof that you signed a file. The author name and the GitHub name are not proof, because anyone can write them into a file.

Publish both fingerprints at the top of the README of your mode, for example:

```text
BLE91 author fingerprint
  On the watch:    665Gh2 C63h3H
  Full (SHA-256):  665b d296 3d3c 182f fd6e 7815 1e47 3f8e 0723 1558 b937 dfcf 45e3 3fb2 8e15 3fbc
```

On the watch, the 12 characters appear on two pages that alternate every 2 seconds: `?  1` with the first six and `?  2` with the last six. The alphabet is `0 1 2 3 4 5 6 8 9 C E G H h n r`. Some pairs differ by a single segment: **G/6, h/n, 8/0, E/C, 9/3, H/h**.

Tell your users:

- Compare the characters on the watch one by one with **the ones you published, not with the ones on the phone**. A phone that received a different file shows the fingerprint of that file.
- The short fingerprint has 48 bits. Finding a key that matches it is expensive but not impossible, and finding one that looks similar is cheaper. This is why the app also shows the full fingerprint.
- If the mode has a GitHub name, the app says "Compare the full fingerprint with the one on the author's GitHub page." The app does not contact GitHub, so users do this themselves. Put the full fingerprint where they can find it.

[Back to contents](#contents)

## 13. Distributing

- **One file**: share `garaj.romod` as it is. You can put it in an archive, but if a single byte changes, it does not install.
- **Version**: for the watch, the version is the time of signing. `version` in the manifest is only shown in the app; raise it for every release to help your users.
- A user who installs the same file again sees "This version is already on the watch." With an older file: "A newer version of this mode is already on the watch."
- **Updates** need the **same key and the same `uid`** ([step 9](#step-9-publish-an-update)).
- **A changed mode by someone else** needs your own key, your own author name and a **new `uid`**. The same `uid` with another key does not install: "Another mode on the watch uses the same number. Remove it first."
- **License**: if you publish the source, include a license file. To join the BLE91 app, the license must allow distribution ([section 15](#15-joining-the-ble91-app)).

[Back to contents](#contents)

## 14. What the user sees

Knowing these pages helps you write `about`, `keys` and your fingerprint notice.

1. **Faces, Modes, Add mode from file**: the user chooses the `.romod`. If the watch software is too old, the app says "Update the watch software first."
2. **Review page**: it shows the title `*Garage`, your `about` text, "What it does on the watch" with your buttons, a sentence about the author ([6.5](#65-author-name-and-ble91)), "Fingerprint you will see on the watch", "Full fingerprint", "Author name", "GitHub name", "Version" and "Size". If the manifest is damaged, the app says "The mode details in the file could not be read and were ignored. The mode can still be installed." and uses the two-character label as the name.
3. **Place**: the page repeats your `about` text and asks for **Main menu** or **Second menu**. An update skips this step and says "A new version of the one on the watch; its settings are kept."
4. **Confirm on watch**: the app sends only the ticket. The watch checks the signature and shows the fingerprint. The app says "Compare the fingerprint on the watch. If it matches, press A; if not, press L." and counts down. After **L** or 30 seconds, nothing is sent to the watch.
5. **Sending to watch**: after **A**, the app sends the mode. The watch compares its hash with the ticket, checks header, `uid` and slot, and installs it without asking again. If a check fails, nothing is installed and the app gives the reason.
6. **Installed**: the list shows `*Garage`. The page of the mode shows your description, "Place", "Settings" if there are any, "Author name", "GitHub name", "Version", "Source" ("File" or "BLE91 update"), "Fingerprint" and "What it does on the watch". The app keeps the text of the manifest, but not the file.

**Remove from watch** on the page of the mode deletes the mode and its data. The app says: "The mode is deleted from the watch. To install it again, you need its file."

[Back to contents](#contents)

## 15. Joining the BLE91 app

The BLE91 app can include your mode as a **bundled mode**, so users can install it without a file. **No mode is on this list today.** The app is ready for it, and each mode is decided separately. The rules are in [`app/THIRD_PARTY.md`](../app/THIRD_PARTY.md):

- **Your file stays unchanged.** The app includes the `.romod` that you signed. BLE91 does not sign it again, and the watch shows **your** fingerprint.
- **The license must allow distribution.** Accepted for now: MIT, BSD-2-Clause, BSD-3-Clause, Apache-2.0 and ISC. Licenses that require offering the source (GPL, MPL) are decided separately.
- **The manifest must be valid and contain `about`.**
- **The app records the details**: file name, `uid`, full fingerprint, SHA-256 hash of the image, license, source repository and commit, and version. Its tests check that the included file matches.
- **The user confirms every installation and update on the watch.** The app updates BLE91's own modes by itself but never touches bundled modes. If an app update brings a newer file, the page of the mode shows "New version available".
- A bundled mode appears in the list even if it is not installed. The user goes directly to choosing a menu, without a review page. Its source is "BLE91 update".
- If a user installs a newer file from you directly, the source changes to "File".

The recorded hash is that of the unsigned `.rom`:

```sh
shasum -a 256 cikti/garaj.rom
```

```text
35d3c3286f98b20d933ba4d0858f56b22cd11474068fed1fbfd889465d2fd290  cikti/garaj.rom
```

To apply, send the BLE91 project your repository, your license and both fingerprints. The way to apply has not been announced yet.

[Back to contents](#contents)

## 16. Troubleshooting

Find the message from the app in the first table. The sections after it cover problems without a clear message.

### 16.1 The installation was refused

| The app says | Answer of the watch | Cause |
|---|---|---|
| "This is not a mode file." | not sent | The file is not a `.romod` |
| "The file is damaged or has been changed." | `ERR Y SIG`, `ERR Y HASH`, `ERR Y HEADER`, or a check in the app | Signature, hash or header does not match. Download the file again. As the author, run `verify-module` |
| "The file is damaged or too large for the watch." | not sent | Wrong size |
| "This mode is not compatible with the software version on the watch." | not sent | The image is not API 2 (old build tool) |
| "The author details in the file are not valid." | `ERR Y KEY` | The key in the ticket is weak or is the kernel's key |
| "This file uses the ID number of one of BLE91's own modes; for safety it is not installed." | `ERR Y UID` | `uid` is 0 or `0x4239xxxx` |
| "This file uses the name BLE91; it will not be installed." | not sent | Reserved author name ([6.5](#65-author-name-and-ble91)) |
| "Another mode on the watch uses the same number. Remove it first." | `ERR Y yuva dolu` | The same `uid` is installed with another key |
| "This mode is already installed on the watch; the list was refreshed, so you can try again." | `ERR Y UID <slot>` | The same `uid` is in another slot |
| "The watch storage could not take this mode (no room left, or it cannot be read); remove another mode from the watch and try again." | `ERR Y STORE` | No room for the entry of the mode |
| "There is no room left on the watch for another mode; remove a mode from the watch and try again." | not sent | All 16 slots are full |
| "This version is already on the watch." | not sent | The same ticket is installed. Sign again |
| "A newer version of this mode is already on the watch." | not sent (would be `ERR Y OLD`) | The file was signed before the installed one |
| "You pressed L on the watch, so it will not take a new mode for 1 minute. Try again in about {seconds} s." | `ERR Y BUSY <1..60>` | **L** was pressed in the last 60 seconds |
| "Another mode is waiting for approval or being installed on the watch. Try again once it has finished." | `ERR Y BUSY W` | Another installation is running |
| "The watch did not accept this mode. Nothing on the watch changed." | another `ERR Y ...` | Other reasons |

### 16.2 The watch does not ask for confirmation

- If the watch software is too old, the app says "Update the watch software first."
- The app does not check `min_kernel` today. If your mode needs a newer kernel, say so in your README as well.
- If the connection broke while sending: "The mode was not installed. Try again after reconnecting."
- If it broke after the fingerprint appeared, the watch keeps asking: "If you press A on the watch, the mode is still installed. If not, it is not. Check the result in Modes."
- A press on **A** in the first second does not count, and neither does a button held since before. This prevents installing by accident.

### 16.3 The mode stopped

The watch closes a mode that crashes, takes more than 3 seconds, touches memory outside its area or exceeds the write limit. The watch restarts once and the other modes keep running. Check these points:

- Is there a long loop in one event? Split long work with `MOD_EV_SECOND` or `MOD_EV_TIMER`.
- Do you call `set` too often? See [section 7.6](#76-storage-get-and-set).
- Do all pointers stay in your RAM window or slot? Never write to a fixed address.
- Do you call functions through pointers? The build tool cannot measure their stack.

### 16.4 The app cannot read the mode details

The mode still installs, but its name becomes the two-character label (such as `*SY`) and the author appears as "--".

- This does not happen if you build with `build.py --author` and sign with `sign-module-open`. Check the output of `verify-module`.
- If it contains "Mod bilgisi okunamadı" or "manifest biti kurulu ama blok okunamadı", build and sign the image again.

[Back to contents](#contents)

## 17. Full example and KApi

This section has the files of the example mode and every function the kernel offers.

### 17.1 `garaj/manifest.json`

```json
{
  "manifest": 1,
  "uid": "0x47415241",
  "label": "GA",
  "slot": 9,
  "flags": 0,
  "name": {"en": "Garage", "tr": "Garaj", "de": "Garage"},
  "author": "Ornek Yazar",
  "github": "ornek-yazar",
  "version": "1.0.0",
  "about": {
    "en": "Counts garage door openings. A opens or closes the door, L shows the counter.",
    "tr": "Garaj kapısının açılışlarını sayar. A kapıyı açar ya da kapatır, L sayacı gösterir.",
    "de": "Zählt, wie oft das Garagentor geöffnet wird. A öffnet oder schließt, L zeigt den Zähler."
  },
  "keys": [
    {"key": "A", "text": {"en": "Open or close", "tr": "Aç ya da kapat", "de": "Öffnen/schließen"}},
    {"key": "L", "text": {"en": "Door or counter", "tr": "Kapı ya da sayaç", "de": "Tor oder Zähler"}},
    {"key": "A_LONG", "text": {"en": "Reset counter", "tr": "Sayacı sıfırla", "de": "Zähler auf null"}}
  ],
  "min_kernel": "0.9.0",
  "settings": [
    {"id": 1, "type": "bool", "label": {"en": "Beep on open", "tr": "Açılınca bip", "de": "Piepton"},
     "default": true},
    {"id": 2, "type": "int",
     "label": {"en": "Auto close", "tr": "Otomatik kapanma", "de": "Auto schließen"},
     "min": 0, "max": 600, "step": 30, "unit": {"en": "s", "tr": "sn", "de": "s"},
     "default": 120},
    {"id": 3, "type": "choice", "label": {"en": "Display", "tr": "Ekran", "de": "Anzeige"},
     "options": [{"en": "Door", "tr": "Kapı", "de": "Tor"},
                 {"en": "Counter", "tr": "Sayaç", "de": "Zähler"}],
     "default": 0}
  ]
}
```

### 17.2 `garaj/garaj.c`

This version is shortened: it does not read the settings and does not store the counter, so the counter starts at zero after a restart. The full version is in the repository. The example is also a test for the build tool, which is why `.data` contains pointers to both the slot and RAM.

```c
#include "modapi.h"

static int open_ = 0;                                       /* .bss */
static int count = 0;                                       /* .bss */
static int view = 1;                                        /* .data: 1 door, 2 counter */
static const char *const words[] = { "CLOSEd", "OPEn  " };  /* .rodata */
const char *const *wp = words;                              /* .data -> flash */
int *cp = &count;                                           /* .data -> RAM */

__attribute__((section(".text.mod_main")))
int mod_main(const KApi *k, int ev, void *arg)
{
    if (ev == MOD_EV_INIT)
        return 1;
    if (ev == MOD_EV_KEY)
    {
        int key = (int) (intptr_t) arg;
        if (key == MOD_KEY_A) { open_ = !open_; if (open_) (*cp)++; view = 1; }
        else if (key == MOD_KEY_L) view = view == 1 ? 2 : 1;
        else if (key == MOD_KEY_A_LONG) { *cp = 0; view = 2; }
        else return 0;
        k->redraw();
        return 1;
    }
    if (ev == MOD_EV_DRAW)
    {
        ModDraw *d = arg;
        d->text[0] = 'G'; d->text[1] = 'A';
        if (view == 1)
        {
            const char *w = wp[open_ ? 1 : 0];
            for (int i = 0; i < 6; i++) d->text[4 + i] = w[i];
        }
        else
        {
            int n = *cp % 1000;
            d->text[7] = (char) ('0' + n / 100);
            d->text[8] = (char) ('0' + n / 10 % 10);
            d->text[9] = (char) ('0' + n % 10);
        }
        return 1;
    }
    return 0;
}
```

### 17.3 KApi

- `k->api` is `KAPI_VER` (1) and `k->size` is `sizeof(KApi)`.
- Pointers you pass to KApi must point into your RAM window. If the kernel only reads from them, they can also point into your slot.
- Every KApi call puts another 32 bytes on the stack.

| Function | What it does |
|---|---|
| `uint32_t ms(void)` | Milliseconds since startup |
| `void clock(ModClock *c)` | Local time: `h m s d mo y wd`, `unix` (seconds since 1970 in local time, without the UTC offset), `set` |
| `void redraw(void)` | Asks for the screen to be drawn again soon |
| `void beep(uint32_t ms)` | Beeps for at most 5000 ms |
| `void light(uint32_t ms)` | Turns on the light for at most 5000 ms |
| `uint32_t random(void)` | A counter mixed with button timing. **Not suitable for encryption** |
| `int send(const uint8_t *b, int n)` | Sends at most 64 bytes to the phone; 0 if not connected. The BLE91 app does not use data from foreign modes |
| `int get(int key, void *v, int max)` | Reads storage key 0..6; returns the length or -1 |
| `int set(int key, const void *v, int n)` | Writes at most 60 bytes; 0 on success. `n` = 0 deletes. Limits: [section 7.6](#76-storage-get-and-set) |
| `int linked(void)` | Whether a paired phone is connected |
| `int adv(const uint8_t *d, int n)` | Bluetooth broadcast. **Always 0** in a foreign mode |
| `void addr(uint8_t out[6])` | The Bluetooth address of the watch |
| `void timer(uint32_t ms)` | Sends one `MOD_EV_TIMER` after `ms` (at most 10000). A new timer replaces the old one |
| `int away(void)` | Whether the connection was lost because the phone moved away. Check `KAPI_HAS(k, away)` first |
| `int steps(int what)` | `MOD_STEPS_TODAY` (0) or `MOD_STEPS_TOTAL` (1); -1 if not available. Call it through `mod_steps` |

Data from `send` arrives on the phone as `J|id|hexadecimal`.

| Group | Constants |
|---|---|
| Flags | `MOD_F_BACKGROUND` 1, `MOD_F_PRESS` 2 |
| Events | `MOD_EV_INIT` 1, `MOD_EV_SHOW` 2, `MOD_EV_HIDE` 3, `MOD_EV_KEY` 4, `MOD_EV_SECOND` 5, `MOD_EV_DRAW` 6, `MOD_EV_PHONE` 7, `MOD_EV_TIMER` 8, `MOD_EV_CONFIG` 9 |
| Storage | `MOD_KEY_SETTINGS` 6 (read-only) |
| Buttons | `MOD_KEY_A` 1, `MOD_KEY_L` 2, `MOD_KEY_A_LONG` 3, `MOD_KEY_L_LONG` 4 |

[Back to contents](#contents)
