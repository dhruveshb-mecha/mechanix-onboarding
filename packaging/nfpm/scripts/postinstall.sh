#!/bin/sh
set -e
# Create the setup account and state directories now, not at first boot, so
# the image is complete when it is built.
systemd-sysusers /usr/lib/sysusers.d/mechanix-onboarding.conf >/dev/null 2>&1 || true
systemd-tmpfiles --create /usr/lib/tmpfiles.d/mechanix-onboarding.conf >/dev/null 2>&1 || true
