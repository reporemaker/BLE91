# Contributing

This page explains how to report a problem, send code and share a mode.

## Report a problem

Open an issue and include:

- the versions of the app and the watch software (**Settings**, **Versions**)
- the model and system version of your phone or Mac
- what you did, what you expected and what happened
- what the watch display showed

## Send code

1. Before a large change, open an issue and discuss the idea.
2. Keep the change small. One pull request solves one problem.
3. Run the tests listed in [`watch/README.md`](watch/README.md) and [`app/README.md`](app/README.md).
4. If you tried the change on a watch, name the board version. If you did not, say so.

## What does not belong in the repository

- Ollee's firmware, bootloader or app, or parts taken from them
- Private keys, passwords and personal data

## Your own mode

Your mode stays in your own repository, so you do not need to send code to BLE91. Publish your `.romod` file and your fingerprint on your own page. The rules for modes that ship with the app are in [`app/THIRD_PARTY.md`](app/THIRD_PARTY.md).

## Version numbers

The app and the watch software share one number with three parts, such as `1.0.0`. Only the project owner raises it.
