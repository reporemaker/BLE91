# Modes by other authors in the app

This file records the modes that other authors wrote and that ship inside the BLE91 app (bundled modes).

**The app contains no such mode today.** The list `kBundledForeign` in `lib/app/bundled_foreign.dart` is empty, and the folder `assets/modules/ext/` does not exist.

## Rules

A mode by another author enters the app only under these conditions:

- **Unchanged file**: the `.romod` file that the author signed goes into `assets/modules/ext/<name>.romod` as it is, without changing a byte. BLE91 does not sign it again.
- **Listed**: the file has an entry in `kBundledForeign` with file name, `uid`, full fingerprint of the author key (SHA-256), SHA-256 of the image, license (SPDX name), source repository and commit, and version.
- **License**: it must allow distribution. MIT, BSD-2-Clause, BSD-3-Clause, Apache-2.0 and ISC are accepted today. Licenses that require you to offer the source, such as GPL and MPL, are decided when the first such mode arrives. The source address must then be recorded here.
- **Checks**: the signature is valid, and the author fingerprint and the image hash match the list, so the reviewed file is the file that ships. The manifest is valid and contains a short description (`about`). The author name is not "BLE91" or similar to it. A file signed with the BLE91 key cannot go into this folder.

Two tests enforce these rules: `test/module_import_test.dart` (`assetViolations`) and `test/bundled_foreign_test.dart`. They fail if a file is missing, not listed, changed, or has a wrong fingerprint, hash or license.

The watch shows the author's fingerprint and asks for a short press of **A** at every installation and update. The app updates BLE91's own modes silently, but it never touches these modes.

Each mode is added separately, after the project owner has checked its license and source and approved it. `assets/modules/ext/` then goes into `pubspec.yaml`, and the table below receives the same data as the list.

## Register

| File | Mode | Author | uid | Author fingerprint (SHA-256) | Image SHA-256 | License | Source (repository, commit) | Version |
|---|---|---|---|---|---|---|---|---|

The table is empty because no mode by another author ships with the app.
