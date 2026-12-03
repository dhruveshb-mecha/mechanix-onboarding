#!/bin/sh
APPDIR="/usr/share/mechanix/mechanix-onboarding"
exec "$APPDIR/mechanix_onboarding" --bundle="$APPDIR" -s "${MECHANIX_SCALE:-1}" "$@"
