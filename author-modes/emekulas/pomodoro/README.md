# Pomodoro

Pomodoro is a work and break timer for BLE91, written by emekulas. It is also an example of a mode that is signed with the author's own key.

By default you work for 25 minutes and take a 5-minute break. After four work phases you get a 15-minute break, and then the timer stops. At the end of each phase the watch beeps three times, the light stays on for 3 seconds and the next phase starts. The timer keeps counting while another screen is open.

The mode needs BLE91 0.9.0 or later.

## Buttons

| Button | In the timer | In the settings |
| --- | --- | --- |
| **A** | Start or pause | Add one. After the maximum, the value returns to the minimum |
| **L** | Reset the cycle. Works only while paused | Next setting |
| **L long** | Go to the next phase | Nothing |
| **A long** | Open the settings | Save and close |

If you leave the screen before you save, the changes are lost.

## Screen

| Screen | Meaning |
| --- | --- |
| `WO 1 25:00` | Work: first work phase, 25 minutes left |
| `SH 1 05:00` | Short break |
| `LO 4 15:00` | Long break |
| `WO  SE  25` | Settings: work is set to 25 minutes |

The colon is visible while the timer runs and disappears when you pause it. From 70 to 79 minutes, the first digit appears as `]`, because the display cannot draw a 7 in that position.

## Settings

You can change the settings on the watch or on the settings page of the mode in the app. Both write to the same place, and the last change wins.

| Setting | On the watch | Range | Default |
| --- | --- | --- | --- |
| Work | `WO` | 1 to 90 min | 25 |
| Short break | `SH` | 1 to 30 min | 5 |
| Long break | `LO` | 1 to 60 min | 15 |
| Rounds | `rn` | 2 to 8 | 4 |

A new time applies at once to a phase that you have not started. Otherwise it applies from the next phase.

## Build and sign

Run these commands from the root of the repository. They use your author key; [Mode development](../../../docs/mode-development.md) explains how to create one and how to set up the tools.

```bash
python3 watch/modules/build.py --author author-modes/emekulas/pomodoro --out author-modes/build
python3 watch/ota/sign.py sign-module-open author-modes/build/pomodoro.rom --key ~/.ble91/yazar.key
python3 watch/ota/sign.py verify-module author-modes/build/pomodoro.romod
```

If you change this mode, sign it with your own key and choose a new `uid` in `manifest.json`.

## Test

The test checks the logic of the timer on your computer, without a watch. Run it from this folder:

```bash
cc -std=c11 -Wall -Wextra -Werror -I../../../watch/firmware/src/core -I../../../watch/modules/sdk test/test_pomodoro.c -o /tmp/test_pomodoro && /tmp/test_pomodoro
```

If the linker on a Mac reports a "tapi error", add `-isysroot "$(xcrun --sdk macosx --show-sdk-path)"` after `cc`.

## Author fingerprint

Compare these characters with the ones on the watch before you press **A** to install:

```
h83984 2nC9HC
```

Full fingerprint (SHA-256):

```
d738 742e 98c9 389a 6a4c 58d7 55bd a469 2f60 3f41 e7ea 229d ebf1 902b 2cf8 73c0
```

## License

[MIT](LICENSE)
