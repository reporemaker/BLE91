# Watch software

The watch side: the BLE91 kernel, its modes, and the tools that sign and upload them.

| Path | Contents |
|---|---|
| `firmware/src` | Kernel. `core/` is logic that does not depend on the hardware, `port/` connects it to ST's Bluetooth stack |
| `firmware/src/test` | Tests that run on the computer |
| `modules` | Modes that come with the app, and the mode SDK |
| `ota` | Tools for Bluetooth uploads, signing and the protocol (Python) |

## Setup

You need macOS or Linux with `git` and `python3`. The setup script supports Linux, but the build has been tried only on a Mac. You do not need `sudo`: everything stays inside this folder.

```sh
cd watch
make setup            # ARM compiler and Python environment
make firmware-test    # kernel tests, on the computer
make modules-test     # mode tests, on the computer
make firmware         # builds the kernel; the first run downloads ST's libraries
```

`make` lists all commands. The tools print their messages in Turkish for now.

> [!WARNING]
> `make update`, `make flash` and `make restore` replace the software on the watch. Keep the watch close and the computer awake until they finish.

## Signing

The watch accepts updates and built-in modes only if they are signed with the BLE91 key. The private key is not in this repository. A watch that uses the BLE91 key therefore rejects a kernel you build yourself.

To make your own version, create a key with `ota/sign.py` and put its public key in both the kernel and the app.

Modes by other authors do not need the BLE91 key. Each author signs with their own.
