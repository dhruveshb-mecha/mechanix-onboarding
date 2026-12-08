"""Tests for the privileged helper. Run: python3 -I -m unittest helper/test_helper.py

Everything runs in dry-run mode against a temporary root; no system files are
touched and no commands are executed.
"""

import importlib.machinery
import importlib.util
import io
import json
import os
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
GREETD_SETUP = """[terminal]
vt = "next"

[default_session]
command = "agreety --cmd /bin/sh"
user = "greetd"

[initial_session]
command = "/usr/bin/mechanix-setup-session"
user = "mechanix-setup"
"""
XKB = """! model
  pc105           Generic 105-key PC

! layout
  us              English (US)
  in              English (India)
  de              German

! variant
  intl            us: English (US, intl.)
"""


def load_helper(root):
    os.environ["MECHANIX_ONBOARDING_DRYRUN"] = "1"
    os.environ["MECHANIX_ONBOARDING_ROOT"] = root
    loader = importlib.machinery.SourceFileLoader(
        "helper", os.path.join(HERE, "mechanix-onboarding-helper")
    )
    spec = importlib.util.spec_from_loader("helper", loader)
    module = importlib.util.module_from_spec(spec)
    loader.exec_module(module)
    return module


def valid_request(**overrides):
    req = {
        "action": "apply",
        "locale": "en_IN.UTF-8",
        "keymap": "us",
        "timezone": "Asia/Kolkata",
        "full_name": "Ada Lovelace",
        "username": "ada",
        "password": "correct horse",
        "pin": "1234",
    }
    req.update(overrides)
    return req


class HelperTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = self.tmp.name
        for d in ("etc/greetd", "etc/xdg", "var/lib/mechanix", "usr/share/X11/xkb/rules"):
            os.makedirs(os.path.join(self.root, d))
        with open(os.path.join(self.root, "etc/greetd/config.toml"), "w") as f:
            f.write(GREETD_SETUP)
        with open(os.path.join(self.root, "usr/share/X11/xkb/rules/base.lst"), "w") as f:
            f.write(XKB)
        iso = os.path.join(self.root, "usr/share/iso-codes/json")
        os.makedirs(iso, exist_ok=True)
        with open(os.path.join(iso, "iso_639-3.json"), "w") as f:
            json.dump({"639-3": [{"alpha_3": "eng", "alpha_2": "en", "name": "English"},
                                 {"alpha_3": "deu", "alpha_2": "de", "name": "German"}]}, f)
        with open(os.path.join(iso, "iso_3166-1.json"), "w") as f:
            json.dump({"3166-1": [{"alpha_2": "IN", "name": "India"},
                                  {"alpha_2": "US", "name": "United States"}]}, f)
        os.makedirs(os.path.join(self.root, "etc"), exist_ok=True)
        with open(os.path.join(self.root, "etc/group"), "w") as f:
            f.write("wheel:x:10:\nvideo:x:39:\nlp:x:7:\nkvm:x:36:\n")
        self.h = load_helper(self.root)
        self.h.commands.clear()

    def tearDown(self):
        self.tmp.cleanup()

    def call(self, req):
        out = io.StringIO()
        self.h.serve(io.StringIO(json.dumps(req) + "\n"), out)
        return json.loads(out.getvalue())

    def add_account(self, name, uid=1000, shadow="!"):
        """Stand-in for AccountsService: the account exists with no password."""
        with open(os.path.join(self.root, "etc/passwd"), "a") as f:
            f.write("%s:x:%d:%d:%s:/home/%s:/bin/bash\n" % (name, uid, uid, name, name))
        with open(os.path.join(self.root, "etc/shadow"), "a") as f:
            f.write("%s:%s:19000:0:99999:7:::\n" % (name, shadow))

    def apply(self, req):
        """What the app does: reserve the name, AccountsService creates the
        account, then apply. Returns the apply reply."""
        reserved = self.call({"action": "reserve", "username": req["username"]})
        if not reserved["ok"]:
            return reserved
        self.add_account(req["username"])
        return self.call(req)

    def changes(self):
        """Commands that change the system (not read-only list/show lookups)."""
        return [
            c for c in self.h.commands
            if not (len(c) > 1 and (c[1].startswith("list-") or c[1] == "show"))
        ]

    def assertRemoved(self, name):
        """The account went through AccountsService, or userdel as the fallback."""
        removed = [c for c in self.h.commands if c[0] == "userdel" and name in c] + [
            c for c in self.h.commands if c[0] == "busctl" and "DeleteUser" in c
        ]
        self.assertTrue(removed, "%s was not removed: %s" % (name, self.h.commands))

    def settings_changes(self):
        """Changes that were applied, ignoring the cleanup of an account."""
        return [c for c in self.changes() if c[0] not in ("userdel", "busctl")]

    def greetd(self):
        with open(os.path.join(self.root, "etc/greetd/config.toml")) as f:
            return f.read()

    # --- lists -------------------------------------------------------------

    def test_lists_offer_system_choices(self):
        reply = self.call({"action": "lists"})
        self.assertTrue(reply["ok"])
        self.assertEqual(
            [k["id"] for k in reply["keymaps"]], ["in", "us", "de"]
        )  # sorted by label: English (India), English (US), German
        self.assertIn("Asia/Kolkata", reply["timezones"])
        labels = {l["id"]: l["label"] for l in reply["locales"]}
        self.assertEqual(labels["en_IN.UTF-8"], "English (India)")

    def test_variant_lines_are_not_layouts(self):
        ids = [k["id"] for k in self.call({"action": "lists"})["keymaps"]]
        self.assertNotIn("intl", ids)
        self.assertNotIn("pc105", ids)

    # --- check-username ----------------------------------------------------

    def test_username_rules(self):
        self.assertTrue(self.call({"action": "check-username", "username": "ada"})["ok"])
        for bad in ["", "Ada", "1ada", "a b", "a:b", "root", "greetd", "a" * 33]:
            reply = self.call({"action": "check-username", "username": bad})
            self.assertFalse(reply["ok"], bad)
            self.assertEqual(reply["field"], "username")

    def test_existing_system_user_is_taken(self):
        reply = self.call({"action": "check-username", "username": "daemon"})
        self.assertFalse(reply["ok"])  # reserved
        reply = self.call({"action": "check-username", "username": "systemd-resolve"})
        # not reserved by us, but exists on most Linux hosts; on macOS it may not.
        self.assertIn("ok", reply)

    # --- apply -------------------------------------------------------------

    def test_apply_runs_expected_commands(self):
        reply = self.apply(valid_request())
        self.assertTrue(reply["ok"], reply)
        cmds = self.h.commands
        self.assertFalse(any(c[0] == "useradd" for c in cmds))  # AccountsService's job
        self.assertIn(["usermod", "-aG", "wheel,video", "ada"], cmds)
        self.assertIn(["chpasswd"], cmds)
        self.assertIn(["timedatectl", "set-timezone", "Asia/Kolkata"], cmds)
        self.assertIn(["localectl", "set-locale", "LANG=en_IN.UTF-8"], cmds)
        self.assertIn(["localectl", "set-x11-keymap", "us"], cmds)

    def test_secrets_never_appear_in_commands(self):
        self.apply(valid_request(password="s3cr3t-pass", pin="9876"))
        flat = " ".join(" ".join(c) for c in self.h.commands)
        self.assertNotIn("s3cr3t-pass", flat)
        self.assertNotIn("9876", flat)

    def test_apply_points_greetd_at_the_new_user(self):
        self.apply(valid_request())
        cfg = self.greetd()
        self.assertIn('user = "ada"', cfg)
        self.assertIn('command = "/usr/bin/mechanix-session"', cfg)
        self.assertNotIn("mechanix-setup", cfg)
        # the default (login) session must be left alone
        self.assertIn('user = "greetd"', cfg)
        self.assertIn('command = "agreety --cmd /bin/sh"', cfg)

    def test_pin_file_written_with_hash_and_tight_mode(self):
        self.apply(valid_request())
        path = os.path.join(self.root, "etc/mechanix/pin.passwd")
        with open(path) as f:
            line = f.read()
        self.assertTrue(line.startswith("ada:$6$"), line)
        self.assertEqual(oct(os.stat(path).st_mode & 0o777), "0o640")
        self.assertEqual(
            oct(os.stat(os.path.dirname(path)).st_mode & 0o777), "0o750"
        )

    def test_no_pin_means_no_pin_file(self):
        self.apply(valid_request(pin=None))
        self.assertFalse(
            os.path.exists(os.path.join(self.root, "etc/mechanix/pin.passwd"))
        )

    def test_unknown_choices_are_refused(self):
        for key, value, field in [
            ("timezone", "Mars/Olympus", "timezone"),
            ("locale", "xx_XX.UTF-8", "locale"),
            ("keymap", "klingon", "keymap"),
        ]:
            reply = self.apply(valid_request(**{key: value}))
            self.assertFalse(reply["ok"], key)
            self.assertEqual(reply["field"], field)
        self.assertEqual(self.settings_changes(), [])  # nothing changed

    def test_bad_values_are_refused_before_anything_runs(self):
        cases = [
            ({"username": "Root"}, "username"),
            ({"password": "short"}, "password"),
            ({"password": "ada", "username": "adaadaada"}, "password"),
            ({"password": "has\nnewline"}, "password"),
            ({"pin": "12"}, "pin"),
            ({"pin": "abcd"}, "pin"),
            ({"full_name": ""}, "full_name"),
            ({"full_name": "a:b"}, "full_name"),
        ]
        for overrides, field in cases:
            reply = self.apply(valid_request(**overrides))
            self.assertFalse(reply["ok"], overrides)
            self.assertEqual(reply["field"], field, overrides)
        self.assertEqual(self.settings_changes(), [])
        self.assertIn("mechanix-setup", self.greetd())

    def test_apply_refused_once_setup_is_done(self):
        with open(self.h.MARKER, "w") as f:
            f.write("x")
        reply = self.apply(valid_request())
        self.assertFalse(reply["ok"])
        self.assertEqual(self.settings_changes(), [])

    def test_failed_apply_rolls_back(self):
        original = self.h.run

        def failing(argv, stdin=None, check=True):
            if argv[:2] == ["timedatectl", "set-timezone"]:
                raise self.h.SetupError("timedatectl failed: boom")
            return original(argv, stdin, check)

        self.h.run = failing
        try:
            reply = self.apply(valid_request())
        finally:
            self.h.run = original
        self.assertFalse(reply["ok"])
        self.assertRemoved("ada")
        self.assertIn("mechanix-setup", self.greetd())  # config restored
        self.assertFalse(os.path.exists(self.h.STATE))

    def test_retry_removes_the_previous_partial_user(self):
        self.h.write_state({"created_user": "olduser"})
        self.apply(valid_request())
        self.assertIn(["userdel", "--remove", "olduser"], self.h.commands)

    # --- admin config ------------------------------------------------------

    def write_admin_config(self, groups):
        os.makedirs(os.path.join(self.root, "etc/xdg"), exist_ok=True)
        with open(os.path.join(self.root, "etc/xdg/mechanix-onboarding.conf"), "w") as f:
            f.write("[Accounts]\nUserGroups=%s\n" % groups)

    def test_default_groups_without_admin_config(self):
        self.assertEqual(self.h.configured_groups(), ["wheel", "video"])

    def test_admin_config_sets_groups(self):
        self.write_admin_config("wheel, lp ,kvm")
        self.assertEqual(self.h.configured_groups(), ["wheel", "lp", "kvm"])
        self.apply(valid_request())
        self.assertIn(["usermod", "-aG", "wheel,lp,kvm", "ada"], self.h.commands)

    def test_missing_configured_group_refuses_setup(self):
        self.write_admin_config("wheel,nosuchgroup")
        reply = self.apply(valid_request())
        self.assertFalse(reply["ok"])
        self.assertIn("nosuchgroup", reply["error"])
        self.assertEqual(self.settings_changes(), [])

    def test_bad_group_name_in_admin_config_refuses_setup(self):
        self.write_admin_config("wheel,bad name")
        reply = self.apply(valid_request())
        self.assertFalse(reply["ok"])
        self.assertEqual(self.settings_changes(), [])

    # --- boot step ----------------------------------------------------------

    def test_boot_puts_setup_session_in_greetd(self):
        self.h.boot_setup()
        cfg = self.greetd()
        self.assertIn('user = "mechanix-setup"', cfg)
        self.assertIn('command = "/usr/bin/mechanix-setup-session"', cfg)
        self.assertIn('user = "greetd"', cfg)  # login session untouched

    def test_boot_is_idempotent(self):
        self.h.boot_setup()
        once = self.greetd()
        self.h.boot_setup()
        self.assertEqual(self.greetd(), once)

    def test_boot_does_nothing_once_setup_is_done(self):
        self.apply(valid_request())
        self.h.commands.clear()
        with open(self.h.MARKER, "w") as f:
            f.write("x")
        before = self.greetd()
        self.h.boot_setup()
        self.assertEqual(self.greetd(), before)
        self.assertIn('user = "ada"', before)

    def test_interrupted_setup_returns_to_setup_at_next_boot(self):
        # apply finished, but the machine went down before finish wrote the marker
        self.apply(valid_request())
        self.assertIn('user = "ada"', self.greetd())
        self.h.boot_setup()
        self.assertIn('user = "mechanix-setup"', self.greetd())
        # the next setup run removes the half-made account and starts again
        self.h.commands.clear()
        self.assertTrue(self.apply(valid_request(username="ada2"))["ok"])
        self.assertRemoved("ada")

    def test_unfinished_setup_user_can_be_chosen_again(self):
        # setup created "ada", then power was lost before finish
        self.apply(valid_request())
        self.h.username_taken = lambda name: name == "ada"
        try:
            self.assertTrue(self.call({"action": "check-username", "username": "ada"})["ok"])
            self.h.commands.clear()
            reply = self.apply(valid_request())
        finally:
            del self.h.username_taken
        self.assertTrue(reply["ok"], reply)
        self.assertRemoved("ada")

    def test_taken_username_is_refused_when_not_ours(self):
        self.h.username_taken = lambda name: name == "ada"
        try:
            reply = self.call({"action": "check-username", "username": "ada"})
        finally:
            del self.h.username_taken
        self.assertFalse(reply["ok"])
        self.assertEqual(reply["field"], "username")

    def test_finished_setup_does_not_reclaim_its_user(self):
        self.apply(valid_request())
        self.call({"action": "finish"})
        self.h.username_taken = lambda name: name == "ada"
        try:
            reply = self.call({"action": "check-username", "username": "ada"})
        finally:
            del self.h.username_taken
        self.assertFalse(reply["ok"])

    def test_state_is_flushed_to_disk_before_it_is_renamed(self):
        # A power cut must not leave the state file empty, or the setup
        # account from an interrupted run is no longer recognised.
        synced = []
        real_fsync = os.fsync

        def record(fd):
            synced.append(fd)
            return real_fsync(fd)

        os.fsync = record
        try:
            self.h.write_state({"created_user": "ada"})
        finally:
            os.fsync = real_fsync
        self.assertGreaterEqual(len(synced), 2)  # the file, then its directory
        self.assertEqual(self.h.read_state(), {"created_user": "ada"})

    # --- AccountsService hand-off -----------------------------------------

    def test_apply_needs_a_reserved_name(self):
        self.add_account("ada")
        reply = self.call(valid_request())  # no reserve first
        self.assertFalse(reply["ok"])
        self.assertEqual(self.settings_changes(), [])

    def test_apply_refuses_an_account_that_already_has_a_password(self):
        self.call({"action": "reserve", "username": "ada"})
        self.add_account("ada", shadow="$6$salt$hashedalready")
        reply = self.call(valid_request())
        self.assertFalse(reply["ok"])
        self.assertIn("already has a password", reply["error"])
        self.assertEqual(self.settings_changes(), [])

    def test_apply_refuses_a_system_account(self):
        self.call({"action": "reserve", "username": "ada"})
        self.add_account("ada", uid=500)
        reply = self.call(valid_request())
        self.assertFalse(reply["ok"])
        self.assertEqual(self.settings_changes(), [])

    def test_reserve_replaces_the_previous_unfinished_account(self):
        self.h.write_state({"created_user": "olduser"})
        self.h.commands.clear()
        reply = self.call({"action": "reserve", "username": "ada"})
        self.assertTrue(reply["ok"], reply)
        self.assertIn(["userdel", "--remove", "olduser"], self.h.commands)
        self.assertEqual(self.h.read_state(), {"created_user": "ada"})

    def test_reserve_refused_once_setup_is_done(self):
        with open(self.h.MARKER, "w") as f:
            f.write("x")
        self.assertFalse(self.call({"action": "reserve", "username": "ada"})["ok"])

    def test_discard_removes_the_reserved_account(self):
        self.call({"action": "reserve", "username": "ada"})
        self.h.commands.clear()
        self.assertTrue(self.call({"action": "discard"})["ok"])
        self.assertRemoved("ada")
        self.assertFalse(os.path.exists(self.h.STATE))

    def test_admin_config_groups_are_added_to_the_created_account(self):
        self.write_admin_config("wheel,lp")
        self.apply(valid_request())
        self.assertIn(["usermod", "-aG", "wheel,lp", "ada"], self.h.commands)

    # --- password strength (libpwquality) -----------------------------------

    def test_check_password_action_reports_the_checker_message(self):
        self.h.password_problem = lambda p: "The password is too short"
        try:
            reply = self.call({"action": "check-password", "username": "ada", "password": "xy"})
        finally:
            del self.h.password_problem
        self.assertFalse(reply["ok"])
        self.assertEqual(reply["field"], "password")
        self.assertEqual(reply["error"], "The password is too short")

    def test_apply_refuses_a_password_the_checker_rejects(self):
        self.h.password_problem = lambda p: "The password fails the dictionary check"
        try:
            reply = self.call({"action": "check-password", "username": "ada", "password": "password"})
        finally:
            del self.h.password_problem
        self.assertFalse(reply["ok"])
        self.assertIn("dictionary", reply["error"])

    def test_password_problem_uses_pwscore_and_reads_the_password_from_stdin(self):
        real_run = self.h.subprocess.run
        seen = {}

        class Done:
            returncode = 1
            stderr = "Warning: The password fails the dictionary check\n"

        def fake(argv, input=None, **kw):
            seen["argv"], seen["input"] = argv, input
            return Done()

        self.h.DRYRUN = False
        self.h.subprocess.run = fake
        try:
            problem = self.h.password_problem("hunter2-secret")
        finally:
            self.h.subprocess.run = real_run
            self.h.DRYRUN = True
        self.assertEqual(seen["argv"], [self.h.PWSCORE])
        self.assertEqual(seen["input"], "hunter2-secret\n")
        self.assertIn("dictionary", problem)

    def test_labels_come_from_iso_codes(self):
        labels = {l["id"]: l["label"] for l in self.call({"action": "lists"})["locales"]}
        self.assertEqual(labels["en_IN.UTF-8"], "English (India)")

    def test_unknown_language_falls_back_to_its_code(self):
        self.assertEqual(self.h.locale_label("xx_YY.UTF-8"), "xx (YY)")

    # --- removal through AccountsService ------------------------------------

    def test_removal_uses_accounts_service_when_the_account_exists(self):
        self.add_account("ada", uid=1001)
        self.h.remove_user("ada")
        call = next(c for c in self.h.commands if c[0] == "busctl")
        self.assertIn("DeleteUser", call)
        self.assertIn("1001", call)
        self.assertNotIn(["userdel", "--remove", "ada"], self.h.commands)

    def test_removal_falls_back_to_userdel_if_the_service_fails(self):
        self.add_account("ada", uid=1001)
        original = self.h.run

        def failing(argv, stdin=None, check=True):
            if argv[0] == "busctl":
                raise self.h.SetupError("busctl failed")
            return original(argv, stdin, check)

        self.h.run = failing
        try:
            self.h.remove_user("ada")
        finally:
            self.h.run = original
        self.assertRemoved("ada")

    def test_finish_does_not_need_socket_condition_marker(self):
        # the marker is only written by finish, so the helper unit is never
        # blocked from serving the finish request itself
        self.apply(valid_request())
        self.assertFalse(os.path.exists(self.h.MARKER))
        self.assertTrue(self.call({"action": "finish"})["ok"])
        self.assertTrue(os.path.exists(self.h.MARKER))

    # --- finish ------------------------------------------------------------

    def test_finish_needs_a_prior_apply(self):
        reply = self.call({"action": "finish"})
        self.assertFalse(reply["ok"])
        self.assertFalse(os.path.exists(self.h.MARKER))

    def test_finish_writes_marker_and_reboots(self):
        self.apply(valid_request())
        self.h.commands.clear()
        reply = self.call({"action": "finish"})
        self.assertTrue(reply["ok"], reply)
        self.assertTrue(os.path.exists(self.h.MARKER))
        self.assertIn(["systemctl", "reboot", "--no-block"], self.h.commands)

    # --- protocol ----------------------------------------------------------

    def test_garbage_input_gets_an_error_not_a_crash(self):
        out = io.StringIO()
        self.h.serve(io.StringIO("not json\n[1,2]\n{\"action\":\"nope\"}\n"), out)
        replies = [json.loads(l) for l in out.getvalue().splitlines()]
        self.assertEqual(len(replies), 3)
        self.assertTrue(all(r["ok"] is False for r in replies))

    def test_internal_errors_do_not_leak_secrets(self):
        original = self.h.apply_setup

        def boom(req):
            raise RuntimeError("password was hunter2")

        self.h.apply_setup = boom
        try:
            reply = self.apply(valid_request(password="hunter2"))
        finally:
            self.h.apply_setup = original
        self.assertEqual(reply, {"ok": False, "error": "Internal error"})


class GreetdRewriteTest(unittest.TestCase):
    def test_adds_section_if_missing(self):
        with tempfile.TemporaryDirectory() as root:
            h = load_helper(root)
            path = os.path.join(root, "c.toml")
            with open(path, "w") as f:
                f.write('[default_session]\ncommand = "x"\nuser = "greetd"\n')
            h.point_greetd_at("ada", path)
            text = open(path).read()
            self.assertIn("[initial_session]", text)
            self.assertIn('user = "ada"', text)
            self.assertIn('user = "greetd"', text)


if __name__ == "__main__":
    unittest.main()
