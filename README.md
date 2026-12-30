# BLE91

Independent watch software and companion app for the **Ollee Watch One** board inside a Casio F-91W.

BLE91 replaces the software on the watch with its own small kernel and pairs it with an app for Android and Mac. There is no account, no server and no tracking.

**Unofficial project.** BLE91 runs on Ollee Watch hardware, but Ollee does not make or support it. This repository contains none of Ollee's firmware, bootloader or app. The app you download includes Ollee's official watch software, unmodified, for one purpose: returning the watch to it. Official product: [olleewatch.com](https://www.olleewatch.com).

## What it does

- **On the watch**: clock, up to six alarms, stopwatch, countdown, battery information, screen sleep, and a lost mode that shows a number of your choice
- **Modes you add from the app**: phone finder, 2FA codes, web requests through the phone, Home Assistant buttons over encrypted Bluetooth, decision ball
- **Your own modes**: write one in C, sign it with your own key and install it from the app. The watch shows the author's fingerprint and asks first
- **Pairing that starts on the watch**: no phone can pair unless you allow it, and the code appears only on the watch
- **Signed updates** over Bluetooth
- **Languages**: English, German, Turkish

## Before you try it

- BLE91 works only on board version **HW 01.05.00**. The app checks this first.
- Installing it erases the official software and all settings on the watch.
- You can return to the official software from the BLE91 app. You need neither the internet nor the Ollee app for this.
- This is an early version. Use it at your own risk.

## Documents

| Document | Read it to |
|---|---|
| [User guide](docs/user-guide.md) | Install BLE91, use the watch, the app and the modes, and return to Ollee's software |
| [Mode development](docs/mode-development.md) | Write your own mode step by step, and look up every field, function and error message |
| [How it works](docs/how-it-works.md) | See what BLE91 touches, what it leaves alone and how it is protected |

## Folders

| Path | Contents |
|---|---|
| [`watch`](watch) | Watch software (C, STM32WB55), modes, signing and upload tools |
| [`app`](app) | App (Flutter) |
| [`docs`](docs) | The documents above |
| [`author-modes`](author-modes) | Example of a mode by an independent author: Pomodoro |

Most code comments are in Turkish.

## License and thanks

BLE91 is [MIT licensed](LICENSE).

- The watch software builds on [ollee-mip](https://github.com/lorah2262-ops/ollee-mip) by Gyle Bugaoan ([MIT](watch/firmware/src/LICENSE.ollee-mip)).
- The STMicroelectronics files in `watch/firmware/src/port`, and the ST libraries that `watch/firmware/src/deps.sh` downloads, stay under [ST's terms](watch/firmware/src/port/LICENSE.ST.md). They may be used only with ST chips.
- Ollee's official watch software in the app download belongs to Ollee. The MIT license of BLE91 does not cover it.
- The Overpass font is under the [SIL Open Font License](app/assets/fonts/OFL.txt).

Thank you to Gregor Simeonov at Ollee for the Watch One board.

Casio, F-91W and Ollee are names of their respective owners. They are used here only to describe compatibility.

A [RE\*maker](https://remaker.ch) project.
