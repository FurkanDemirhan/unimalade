# Contributing to Unimalade

Thank you for helping! You do not need the phone: most work can be tested in QEMU. Short and tested beats big and perfect.

## Never post or commit
These rules have no exceptions. A pull request or issue that breaks one is closed or edited.
* **Private data:** IMEI, serial numbers, MAC addresses, e-mail, Wi-Fi names, accounts. Look through logs, `getprop` output and screenshots first.
* **EFS or modem backups.** They hold your phone's IMEI.
* **Vendor files:** firmware, `.so` files from a phone, `boot.img` or `system.img` with such parts. Link to where they come from instead.
* **Keys, tokens, passwords.**
* **Paid or copied code** without a licence that allows it. Say where code comes from.

## Issues
Search first, also the closed ones. One problem per issue. Use the form that fits:

| You have | Form |
|---|---|
| An app or the system crashes or behaves wrongly | **Bug** |
| The build fails, or you want to bring up another device | **Build or port** |
| A wish or an idea | **Idea** |

* A crash without a log can rarely be fixed. Get one with `adb logcat -v time > log.txt` right after the crash.
* Say what you tested **on**: phone model, or QEMU, and the version (Settings, About phone).
* English if you can. Other languages are fine too.
* A security hole: open an issue that only says "security, please contact me", without details.
* Images with Samsung's files are never shared: please do not ask for or post links to one. How to install without them: [wiki/Install.md](wiki/Install.md).

## Pull requests
1. For anything big (a new component, a change of how things look, a new Android version) **open an issue first**, so you do not work for nothing.
2. Fork, make a branch, change **one thing per pull request**.
3. Test it, and write down **what you ran and what came out**. "Not tested" is allowed, hiding it is not.
4. Fill in the template.

### Where your change goes
| You change | Put into the pull request |
|---|---|
| Scripts, tests, docs, `overlay/` | The files themselves |
| AOSP 4.2.2 source (`aosp-4.2.2/`) | Commit on branch `jbr-dev` of that project, run `scripts/export-patches`, commit the result in `patches/` |
| The ART tree (`aosp-art/`, what the current images are built from) | A plain-text diff `contrib/SHORT-NAME.patch`, paths relative to `aosp-art/`. Do not touch `publish/art/aosp-art.diff.xz`, it is generated |
| Another device | A guide or facts in `docs/`, scripts in `scripts/`; device trees and kernels stay in their own repository, link them |

### What we look at
* **Apps come first:** app compatibility, then the original Holo look, then size and memory.
* New things users see are **off by default**.
* It must run on a phone with 1 GB of memory. Name the cost in memory, size and start time.
* Take only what is needed from newer Android versions. Features up to Android 17 are welcome, the first goal stays Android 10.
* A backport gets a row in `docs/04-backport-and-app-compat.md`; a build failure and its fix goes into `docs/BUILD-LOG.md`; a speed or memory change needs numbers before and after in `docs/OPTIMIZATION-LOG.md`.
* A fix comes with a small test where that is possible (`tests/selftest/`).
* Builds run in the container (`scripts/dsh`), never directly on your computer.
* AI tools are fine, this project uses them too. **You** must have read and run the result, and you answer the questions about it.

### Tests
| Change | Run at least |
|---|---|
| Docs | Nothing, but check your links |
| Scripts | The script, once for real |
| Framework, libraries | Self-tests: `scripts/compat-selftest.py --qemu` |
| Anything many apps use | Also the app test: `scripts/corpus-parallel.sh 4 TAG artifacts/qemu_art` |

You cannot run the big ones? Say so, we run them before merging.

### After the review
The main tree is kept outside GitHub and copied here (the "Sync to ..." commits). Your pull request is merged here with your name, then taken over into the main tree.
It can take some days: a change to the system is built and tested with 375 apps first.

## Licence
You agree that your contribution has the licence of the place it goes to: code Apache-2.0, docs CC BY 4.0, kernel patches GPL-2.0, changed
upstream files keep their own (see [NOTICE](NOTICE)).

## Be kind
Criticise code, not people. Beginners are welcome. Insults, spam and advertising are removed.
