#!/usr/bin/env fish
# Load the whitelist and print entry counts as "paths terms".
# Used by config.test.sh.
set -l dir (path dirname (status filename))
source (path resolve $dir/../lib/config.fish)
__sysdr_config_load
echo (count $sysdr_paths) (count $sysdr_terms)
