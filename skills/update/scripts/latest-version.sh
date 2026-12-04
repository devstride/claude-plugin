#!/usr/bin/env bash
# Print the newest published release where this machine's registration points: DevStride's catalog
# when the devstride catalog is registered from it, else the public repository's tags. `--json` also
# includes the source it read from (and, for a tag, its peeled commit).
set -u
exec python3 "$(dirname "$0")/update-plugin.py" latest "$@"
