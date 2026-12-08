# Mechanix Onboarding

First-boot setup for Mechanix OS, built with Flutter eLinux like the other
Mechanix apps. On the first boot of an image that has no user account, the
person picks their language, keyboard layout and time zone, then creates their
own account (full name, username, password, optional lock screen PIN). After
that the device restarts into the new account.

The flow follows the standard distribution first-boot flow (Fedora's initial
setup, `gnome-initial-setup`): language → keyboard → time zone → account.
Root stays locked; the first account is an administrator (`wheel`).

## How it works

```
every boot while /var/lib/mechanix/setup-done is missing
  mechanix-onboarding-boot.service (oneshot, before greetd)
     └─ points greetd's [initial_session] at the setup account
first boot
  greetd [initial_session]  user=mechanix-setup
     └─ /usr/bin/mechanix-setup-session      compositor + this app (no launcher)
           └─ mechanix_onboarding (Flutter, runs unprivileged)
                 │  JSON lines over /run/mechanix-onboarding/helper.sock
                 ▼
           mechanix-onboarding-helper@.service   (root, socket-activated)
              useradd · chpasswd · PIN file · timedatectl · localectl ·
              rewrites greetd's [initial_session] to the new user ·
              finish: writes the marker, reboots
              boot: (run by the boot unit) selects the setup session

every later boot: marker exists → the socket and setup units are skipped,
greetd starts mechanix-session as the new user as before.
```

Account creation: the app asks the helper to reserve the name, then creates
the account through AccountsService (`CreateUser`, administrator), then asks
the helper to finish it (password, PIN, groups, settings). A polkit rule lets
only the setup account make that one call. If anything fails after the account
exists, the helper removes it again.

| Part | Where | Runs as |
|---|---|---|
| Setup UI | `lib/` | `mechanix-setup` (no privileges) |
| Privileged helper | `helper/mechanix-onboarding-helper` | root, per connection |
| Socket, units, setup session | `system/` | systemd / greetd |
| Packaging | `packaging/nfpm/` | RPM `mechanix-onboarding` |

Why a helper instead of polkit + AccountsService: the helper validates every
value again (the UI isn't trusted), applies everything in one step, and rolls
the user back if any later step fails. Its socket is owned by `mechanix-setup`
with mode `0600` and only exists until setup is done, so there is no polkit
rule to get wrong. See the module docstring in the helper for the protocol.

### Security properties

- The UI never runs as root and holds no privileges; the helper accepts only a
  fixed set of requests from the `mechanix-setup` account.
- Passwords and PINs go to `chpasswd` / `openssl passwd -stdin` over stdin,
  never in argv or logs; unexpected errors are reported as "Internal error"
  without details.
- Locale, keyboard layout and time zone must be members of what the system
  itself lists; usernames are checked against a strict pattern, a reserved
  list, and existing users and groups.
- If power is lost mid-setup, the next boot selects the setup session again
  (the boot unit runs until the marker exists); a retry removes the half-made account.
- After `finish` the marker exists, the socket's `ConditionPathExists` fails,
  and the helper refuses `apply` even if reached some other way.
- A failed or interrupted `apply` removes the half-created user, so setup can
  simply be run again.

## Build and test (macOS)

Everything builds in a Fedora 45 arm64 container with `flutter-elinux` 3.47.1,
the same stack as the other Mechanix apps' CI, using Apple's `container`.

```sh
tools/build.sh test      # flutter analyze + unit/widget tests
tools/build.sh rpm       # release bundle + dist/mechanix-onboarding-*.rpm
python3 -I helper/test_helper.py     # helper tests (dry-run, no root needed)
```

Design/test the UI without any system changes by running it against an
in-memory backend: `MECHANIX_ONBOARDING_FAKE=1 mechanix_onboarding`.

## Try it in a VM

In `mecha-make`, put the RPM in `mkosi.packages/` and build the arm64 image
with the `onboarding` and `qemu-vm` profiles, then boot it:

```sh
cp ../mechanix-onboarding/dist/*.rpm mkosi.packages/
./build-macos.sh && ./run-qemu-macos.sh
```

## Not done yet

- **On-screen keyboard.** The Comet is touch-only, but the setup session has no
  keyboard: the system's one lives inside `mechanix-launcher`, together with the
  lock screen, status bar and quick settings, and has no mode that runs on its
  own. Verified in a VM:
  - With the full launcher running, the keyboard does pop up for this app when
    it is started with `-k` (`--onscreen-keyboard`), and the compositor shrinks
    the app to the space above it.
  - Starting the whole launcher in the setup session is not an option: it locks
    the session at start and on idle, and `mechanix-setup` has no password or
    PIN to unlock with.
  - Needed: a keyboard-only mode in `mechanix-launcher` (e.g. an env var that
    skips lock/panel/home), started for the `mechanix-setup` user, plus a
    compact layout here for when only about half the screen is left. Until
    then the fields need a hardware keyboard.
- **Wi-Fi page** (Fedora's flow has one). Needs NetworkManager access for the
  setup account; it should reuse the approach in `mechanix-settings`.
- **Translations.** The UI is English only. The language page lists whatever
  locales are installed in the image (`localectl list-locales`); add
  `glibc-langpack-*` packages to the image to offer more.
- **Keyboard layout.** Applied through `localectl set-x11-keymap` as it is
  picked, and again at the end. Whether `mechanix-compositor` picks that up on
  the device is not verified yet.

Time zone, language and keyboard are applied over D-Bus (timedated and localed)
as the person picks them, so the screens behind the wizard follow. The setup
account may call only those actions, plus creating the user, through
`system/polkit-1/rules.d/50-mechanix-onboarding.rules`.
