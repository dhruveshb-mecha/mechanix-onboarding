# Mechanix first-boot setup: how it works

This explains what the image used to do, what changed, and how a fresh device
goes from power-on to the lock screen. The diagrams are Mermaid and render on
GitHub, in VS Code (with a Mermaid extension), and in most Markdown viewers.

---

## 1. The short version

| | Before | Now |
|---|---|---|
| Who the first account is | `mecha`, baked into the image | Chosen by the person on the device |
| Password | `MECHA_USER_PASSWORD` in `mkosi.env` at build time | Typed on the device |
| Lock-screen PIN | `MECHANIX_LOCKSCREEN_PIN` at build time | Entered on the device (optional) |
| Account created by | `useradd` in postinst | AccountsService (`CreateUser`), then the helper sets the password and PIN |
| Language, keyboard, time zone | Fixed in the image (Kolkata, default locale) | Chosen on the device, applied to the system as picked |
| Time zone the image starts on | `Asia/Kolkata` | `UTC` (the wizard asks for the real one) |
| Build-time secrets | Required | Not used by the `onboarding` profile |
| First boot | Straight to the `mecha` session | Setup screens first, then reboot into the new account |
| Shipped in | `mecha-make` postinst only | Separate app and RPM: `mechanix-onboarding` |

---

## 2. What we had before

```mermaid
flowchart LR
    env["mkosi.env<br/>MECHA_USER_PASSWORD (required)<br/>MECHANIX_LOCKSCREEN_PIN (optional)"]
    post["mkosi.postinst.chroot"]
    user["useradd mecha<br/>chpasswd<br/>groups: wheel, video"]
    pin["/etc/mechanix/pin.passwd<br/>(if PIN set)"]
    greetd["greetd [initial_session]<br/>user = mecha"]
    boot["First boot:<br/>mechanix-session as mecha<br/>(lock screen)"]

    env --> post --> user
    post --> pin
    user --> greetd --> boot
    pin -.-> boot
```

**Problems with this:**
- Every device from the same build gets the same account and password.
- The password lives in a build file, and the image has to be rebuilt to change it.
- No language, keyboard or time-zone choice. Time zone is hardcoded to `Asia/Kolkata`.

---

## 3. What we changed

### 3.1 The pieces

```mermaid
flowchart TB
    subgraph repo1["mecha-make (image repo)"]
        prof["profiles/onboarding.conf<br/>installs the RPM from its release URL"]
        postn["mkosi.postinst.chroot<br/>onboarding branch: no user created,<br/>time zone starts on UTC"]
    end

    subgraph repo2["mechanix-onboarding (new app repo)"]
        app["lib/ — Flutter UI (runs unprivileged)<br/>AccountsService and systemd D-Bus clients"]
        helper["helper/ — root helper, validates and finishes"]
        sys["system/ — systemd units, sysusers, tmpfiles,<br/>polkit rule, setup session script"]
        pkg["packaging/nfpm/ — builds the RPM"]
        ci[".github/workflows — builds RPM,<br/>publishes GitHub release"]
    end

    ci --> pkg --> rpm[("mechanix-onboarding RPM<br/>GitHub release canary-N")]
    rpm --> prof
    prof --> image[("Comet image")]
    postn --> image
```

| Piece | Job |
|---|---|
| **Flutter app** (`lib/`) | The screens: language → keyboard → time zone → account → PIN → finish. Runs as `mechanix-setup`, with no privileges. Creates the account through AccountsService, and applies time zone, language and keyboard as they are picked (`system_settings.dart`). |
| **Helper** (`helper/mechanix-onboarding-helper`) | Runs as root, once per request. `reserve` records the name, `discard` removes a reservation, `apply` finishes the account (password, PIN, groups, settings, greetd) and rolls back on failure, `finish` writes the marker and reboots. `boot` selects the setup session. |
| **Polkit rule** (`system/polkit-1/`) | Lets the setup account, from its local active session, create the user and change time zone, language and keyboard. Nothing else. |
| **Systemd units** (`system/`) | The socket, the boot unit, the setup session and the setup-only user. They stop existing once setup is done. |
| **Image changes** (`mecha-make`) | The `onboarding` profile skips the `mecha` account, starts the setup session at boot, and starts the time zone on UTC. |

### 3.2 Screens the person sees

```mermaid
flowchart LR
    W[Welcome] --> L[Language]
    L --> K[Keyboard]
    K --> T[Time zone]
    T --> A[Account<br/>name, username, password]
    A --> P[PIN<br/>optional]
    P --> F[Finish<br/>Start]
    F --> R[(Device reboots<br/>into new account)]
```

Shortcuts: Ctrl+Enter = Next, Alt+Left = Back. There is no on-screen keyboard
yet, so a USB keyboard is needed for the text fields.

---

## 4. First boot, step by step (systemd view)

```mermaid
sequenceDiagram
    autonumber
    participant SD as systemd
    participant GR as greetd
    participant SS as mechanix-setup-session
    participant CO as mechanix-compositor
    participant UI as Flutter app (mechanix-setup)
    participant SK as helper.socket
    participant HE as helper (root, per connection)
    participant AS as AccountsService
    participant TD as timedated / localed

    SD->>SD: boot unit: greetd [initial_session] = mechanix-setup (only if marker absent)
    SD->>SK: start socket (only if marker is absent)
    SD->>GR: start greetd
    GR->>SS: [initial_session] runs as mechanix-setup
    SS->>CO: systemctl --user start compositor
    SS->>UI: systemctl --user start mechanix-onboarding
    UI->>SK: lists
    SK->>HE: spawn helper
    HE-->>UI: locales, keymaps, time zones, current values
    UI->>TD: time zone / language / keyboard, as each is picked
    UI->>SK: check-username (as the person types)
    SK->>HE: spawn helper
    HE-->>UI: ok / error
    UI->>SK: reserve (username)
    SK->>HE: spawn helper: remember the name
    UI->>AS: CreateUser (name, full name, administrator)
    AS-->>UI: account created
    UI->>SK: apply (password, PIN, locale, keymap, tz)
    SK->>HE: spawn helper
    Note over HE: check the account (not a system account,<br/>no password yet), usermod -aG,<br/>chpasswd, PIN file, timedatectl,<br/>localectl, rewrite greetd [initial_session]
    HE-->>UI: ok (on failure: account removed again)
    UI->>SK: finish
    SK->>HE: spawn helper
    Note over HE: write /var/lib/mechanix/setup-done<br/>systemctl reboot
    HE-->>SD: reboot
```

What each systemd piece does:

| Piece | Where | Role |
|---|---|---|
| `mechanix-onboarding-helper.socket` | `system/systemd/system/` | Listens on `/run/mechanix-onboarding/helper.sock`. Owned by `mechanix-setup`, mode 0600. `Accept=yes`, so each connection gets its own helper. Enabled by the preset `85-mechanix-onboarding.preset`. |
| `mechanix-onboarding-helper@.service` | `system/systemd/system/` | The helper itself. Hardened (`NoNewPrivileges`, `PrivateTmp`, kernel protections). Logs go to the journal. |
| `mechanix-onboarding.service` | `system/systemd/user/` | The Flutter app. Bound to the compositor. Restarts on failure. |
| `mechanix-setup-session` | `system/bin/` | The script greetd runs. Starts the compositor and the app, waits for the app to exit, then stops the compositor. |
| `sysusers.d/mechanix-onboarding.conf` | `system/sysusers.d/` | Creates the fixed `mechanix-setup` system account (plain `u`, not `u!`, which greetd rejects as expired), in group `video`. |
| `mechanix-onboarding-boot.service` | `system/systemd/system/` | Oneshot before greetd, runs while the marker is absent. Points greetd at the setup session, so an interrupted setup always comes back to setup. |
| `polkit-1/rules.d/50-mechanix-onboarding.rules` | `system/polkit-1/` | The allowlist described in 3.1. |
| `xdg/mechanix-onboarding.conf` | `system/xdg/` | Admin setting `[Accounts] UserGroups` (default `wheel,video`). Installed to `/etc/xdg`. |
| `tmpfiles.d/mechanix-onboarding.conf` | `system/tmpfiles.d/` | Creates `/var/lib/mechanix` (marker and state) and `/run/mechanix-setup` (the setup account's home). |
| `85-mechanix-onboarding.preset` | `system/presets/` | Enables the boot unit and the socket in the image. |

---

## 5. Decision tree: what happens on each boot

```mermaid
flowchart TD
    B([Power on]) --> M{"/var/lib/mechanix/setup-done<br/>exists?"}
    M -- No --> S0["Boot unit points greetd at the setup session"]
    S0 --> S1["Socket and setup units start"]
    S1 --> S2["greetd: [initial_session]<br/>= mechanix-setup + setup session"]
    S2 --> S3["Person completes setup"]
    S3 --> S4["reserve, AccountsService creates the account,<br/>apply finishes it, greetd rewritten"]
    S4 --> S5["helper finish:<br/>marker written, reboot"]
    S5 --> B
    S4 -. "power lost before finish" .-> B

    M -- Yes --> N1["Socket and setup units skipped<br/>(ConditionPathExists fails)"]
    N1 --> N2["greetd: [initial_session]<br/>= new user + mechanix-session"]
    N2 --> N3([Lock screen, then the desktop])

    S3 -. "app crashes" .-> R["mechanix-onboarding restarts<br/>(Restart=on-failure)"]
    R --> S3
    S4 -. "any step fails" .-> RB["helper rolls back:<br/>account removed, greetd restored"]
    RB --> S3
```

---

## 6. Build-time flow (what `mecha-make` does)

```mermaid
flowchart LR
    A["build-macos.sh or CI<br/>PROFILE=comet,onboarding"] --> B["mkosi build"]
    B --> C["Packages: installs<br/>mechanix-onboarding RPM<br/>(pinned release URL, with accountsservice)"]
    C --> D["RPM postinstall:<br/>systemd-sysusers + tmpfiles<br/>create mechanix-setup"]
    D --> E["Preset: enable boot unit and helper socket"]
    E --> F["mkosi.postinst.chroot<br/>onboarding branch:<br/>no user, check setup pieces exist,<br/>time zone UTC"]
    F --> G[("mechanix-os.raw<br/>flash to device")]
```

Build check: if `/usr/bin/mechanix-setup-session` or the `mechanix-setup` user
is missing, the build fails with a message, so a broken image can't be made by
accident.

---

## 7. Security in one paragraph

The screens run as `mechanix-setup`, which has no password and no privileges.
The setup account can ask the helper for four things through a socket that only
that user can open, and it can use polkit for the account creation and the
three settings listed in 3.1, from its local active session only. The helper is
root, so it checks everything again: usernames against a strict pattern and a
reserved list, the new account's UID and password state, and locale, keymap and
time zone against what the system lists. Passwords and PINs are passed over
stdin, never on the command line or in logs. Once setup is done, the marker
file disables the socket and the helper, and the setup account has nothing left
to call.

---

## 8. Known gaps

| Gap | Effect | Status |
|---|---|---|
| No on-screen keyboard | Needs a USB keyboard during setup on the touch-only Comet | Needs a keyboard-only mode in `mechanix-launcher` |
| No Wi-Fi page | Connect Wi-Fi after login from Settings | Skipped for now by decision |
| Setup interrupted after `apply` but before `finish` | Next boot runs the boot unit again, which points greetd back at setup; the retry uses the same name | Fixed |
| English UI only | Language list shows installed locales; text stays English | Translations not started |
| `u` vs `u!` for `mechanix-setup` | `u!` marks the account expired, and greetd refuses to start its session (`ACCT_EXPIRED`) | Plain `u` used; `u!` must not be used |
| Live settings on the device | The picks reach timedated and localed in QEMU; the keyboard layout reaching the compositor is not verified on the device | To check on the device |
| Real hardware | Tested in QEMU only | Device test next |

---

## 9. Where to look in the code

| Question | File |
|---|---|
| What screens and in what order? | `lib/features/onboarding/cubit/onboarding_cubit.dart` |
| How the account is created and applied | `lib/core/backend/setup_backend.dart`, `lib/core/backend/account_creator.dart` |
| Live time zone, language, keyboard | `lib/core/backend/system_settings.dart` |
| What does the helper accept? | `helper/mechanix-onboarding-helper` (module docstring) |
| Socket and helper units | `system/systemd/system/mechanix-onboarding-helper*` |
| Polkit allowlist | `system/polkit-1/rules.d/50-mechanix-onboarding.rules` |
| Setup session script | `system/bin/mechanix-setup-session` |
| Image wiring | `mecha-make-latest/mkosi.postinst.chroot`, `mkosi.profiles/onboarding.conf` |
| Build the RPM | `.github/workflows/build-app-aarch64.yml`, `packaging/nfpm/nfpm.yaml` |
