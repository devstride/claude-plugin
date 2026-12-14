#!/bin/bash
# skills/release/scripts/promote.sh <commit> [--release <name>] [--override-post-deploy] | production <commit> | doctor
# Dispatches the promotion workflow for a release commit and waits for it (it merges a pull request
# into production):
# PROMOTION: PROMOTED (0) · REFUSED (1) · RUNNING | UNKNOWN (2). `production` says whether production
# holds anything the commit lacks; `doctor` names what is missing.
# Contract: promote.py and references/promotion.md.
exec python3 "$(cd "$(dirname "$0")" && pwd)/promote.py" "$@"
