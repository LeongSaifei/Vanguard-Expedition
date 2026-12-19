#!/bin/sh
# Root-owned forced command for the restricted duel-publish SSH key.
set -eu
case "${SSH_ORIGINAL_COMMAND:-}" in
    "rsync --server "*) exec /usr/bin/rrsync -wo -munge /var/lib/duel-publish/incoming ;;
    deploy) exec /usr/bin/sudo -n /usr/bin/python3 -I -B /usr/local/libexec/duel-race/install_release.py ;;
    *) exit 64 ;;
esac
