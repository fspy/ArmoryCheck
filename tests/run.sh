#!/usr/bin/env bash
set -euo pipefail
exec lua5.1 "$(dirname "$0")/test_addon.lua"
