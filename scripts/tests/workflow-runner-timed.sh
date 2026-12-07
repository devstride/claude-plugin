#!/bin/bash
# The two sections of workflow-runner.sh that time themselves by the wall clock (a 400 KB line held
# to a one-second secret scan; a server that never answers, given up on inside a 4 to 9 second
# window). They run here, alone, from run.sh's SERIAL list; workflow-runner.sh runs every other
# section beside the other scripts.
WORKFLOW_RUNNER_TIMED=1 exec bash "$(dirname "$0")/workflow-runner.sh"
