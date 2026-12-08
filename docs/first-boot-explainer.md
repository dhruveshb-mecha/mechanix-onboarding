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
| Language, keyboard, time zone | Fixed in the image (`Asia/Kolkata`, default locale) | Chosen on the device |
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

### 3.1 Three pieces

```mermaid
flowchart TB
    subgraph repo1["mecha-make (image repo)"]
        prof["profiles/onboarding.conf<br/>installs the RPM from its release URL"]
        postn["mkosi.postinst.chroot<br/>onboarding branch: no user created,<br/>greetd points at mechanix-setup"]
    end

    subgraph repo2["mechanix-onboarding (new app repo)"]
        app["lib/ — Flutter UI (runs unprivileged)"]
        helper["helper/ — root helper, validates and applies"]
        sys["system/ — systemd units, sysusers, tmpfiles,<br/>setup session script"]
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
| **Flutter app** (`lib/`) | The screens: language → keyboard → time zone → account → PIN → finish. Runs as `mechanix-setup`, with no privileges. |
| **Helper** (`helper/mechanix-onboarding-helper`) | Runs as root, once per request. Checks every value again, then creates the account, sets the password, PIN, locale, keymap and time zone, and points greetd at the new user. Rolls back on failure. |
| **Systemd units** (`system/`) | Create the socket, the setup session and the setup-only user, and make sure they stop existing once setup is done. |
| **Image changes** (`mecha-make`) | The `onboarding` profile skips the `mecha` account and starts the setup session at boot instead. |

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

    SD->>SK: start socket (only if /var/lib/mechanix/setup-done is absent)
    SD->>SD: boot unit: greetd [initial_session] = mechanix-setup (only if marker absent)
    SD->>GR: start greetd
    GR->>SS: [initial_session] runs as mechanix-setup
    SS->>CO: systemctl --user start compositor
    SS->>UI: systemctl --user start mechanix-onboarding
    UI->>SK: lists
    SK->>HE: spawn helper
    HE-->>UI: locales, keymaps, time zones
    UI->>SK: check-username (as the person types)
    SK->>HE: spawn helper
    HE-->>UI: ok / error
    UI->>SK: apply (locale, keymap, tz, name, user, password, PIN)
    SK->>HE: spawn helper
    Note over HE: validate everything<br/>useradd, chpasswd, PIN file,<br/>timedatectl, localectl,<br/>rewrite greetd [initial_session]
    HE-->>UI: ok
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
| `sysusers.d/mechanix-onboarding.conf` | `system/sysusers.d/` | Creates the fixed `mechanix-setup` system account, in group `video`. |
| `mechanix-onboarding-boot.service` | `system/systemd/system/` | Oneshot before greetd, runs while the marker is absent. Points greetd at the setup session, so an interrupted setup always comes back to setup. |
| `xdg/mechanix-onboarding.conf` | `system/xdg/` | Admin setting `[Accounts] UserGroups` (default `wheel,video`). Installed to `/etc/xdg`. |
| `tmpfiles.d/mechanix-onboarding.conf` | `system/tmpfiles.d/` | Creates `/var/lib/mechanix` (marker and state) and `/run/mechanix-setup` (the setup account's home). |
| `85-mechanix-onboarding.preset` | `system/presets/` | Enables the socket in the image. |

---

## 5. Decision tree: what happens on each boot

```mermaid
flowchart TD
    B([Power on]) --> M{"/var/lib/mechanix/setup-done<br/>exists?"}
    M -- No --> S0["Boot unit points greetd at the setup session"]
    S0 --> S1["Socket and setup units start"]
    S1 --> S2["greetd: [initial_session]<br/>= mechanix-setup + setup session"]
    S2 --> S3["Person completes setup"]
    S3 --> S4["helper apply:<br/>user created, greetd rewritten"]
    S4 --> S5["helper finish:<br/>marker written, reboot"]
    S5 --> B
    S4 -. "power lost before finish" .-> B

    M -- Yes --> N1["Socket and setup units skipped<br/>(ConditionPathExists fails)"]
    N1 --> N2["greetd: [initial_session]<br/>= new user + mechanix-session"]
    N2 --> N3([Lock screen, then the desktop])

    S3 -. "app crashes" .-> R["mechanix-onboarding restarts<br/>(Restart=on-failure)"]
    R --> S3
    S4 -. "any step fails" .-> RB["helper rolls back:<br/>userdel, restore greetd"]
    RB --> S3
```

---

## 6. Build-time flow (what `mecha-make` does)

```mermaid
flowchart LR
    A["build-macos.sh or CI<br/>PROFILE=comet,onboarding"] --> B["mkosi build"]
    B --> C["Packages: installs<br/>mechanix-onboarding RPM<br/>(pinned release URL)"]
    C --> D["RPM postinstall:<br/>systemd-sysusers + tmpfiles<br/>create mechanix-setup"]
    D --> E["Preset: enable helper socket"]
    E --> F["mkosi.postinst.chroot<br/>onboarding branch:<br/>no user, check setup pieces exist,<br/>greetd -> mechanix-setup"]
    F --> G[("mechanix-os.raw<br/>flash to device")]
```

Build check: if `/usr/bin/mechanix-setup-session` or the `mechanix-setup` user
is missing, the build fails with a message, so a broken image can't be made by
accident.

---

## 7. Security in one paragraph

The screens run as `mechanix-setup`, which has no password and no privileges.
They can only send four requests to the helper through a socket that only that
user can open. The helper is root, so it checks everything again: usernames
against a strict pattern and a reserved list, locale, keymap and time zone
against what the system lists, and passwords and PINs are passed over stdin,
never on the command line or in logs. Once setup is done, the marker file
disables the socket and the helper, so there is nothing left to call.

---

## 8. Known gaps

| Gap | Effect | Status |
|---|---|---|
| No on-screen keyboard | Needs a USB keyboard during setup on the touch-only Comet | Needs a keyboard-only mode in `mechanix-launcher` |
| No Wi-Fi page | Connect Wi-Fi after login from Settings | Not started |
| Setup interrupted after `apply` but before `finish` | Next boot runs the boot unit again, which points greetd back at setup; the retry removes the half-made account | Fixed (stage 1) |
| English UI only | Language list shows installed locales; text stays English | Translations not started |
| `u` vs `u!` for `mechanix-setup` | `u!` marks the account expired, and greetd refuses to start its session (`ACCT_EXPIRED`) | Plain `u` used; `u!` must not be used |
| Real hardware | Tested in QEMU, then flashed to Comet | Device test in progress |

---

## 9. Where to look in the code

| Question | File |
|---|---|
| What screens and in what order? | `lib/features/onboarding/cubit/onboarding_cubit.dart` |
| What does the helper accept? | `helper/mechanix-onboarding-helper` (module docstring) |
| Socket and helper units | `system/systemd/system/mechanix-onboarding-helper*` |
| Setup session script | `system/bin/mechanix-setup-session` |
| Image wiring | `mecha-make-latest/mkosi.postinst.chroot`, `mkosi.profiles/onboarding.conf` |
| Build the RPM | `.github/workflows/build-app-aarch64.yml`, `packaging/nfpm/nfpm.yaml` |
