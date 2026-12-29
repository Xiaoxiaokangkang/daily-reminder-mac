#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
work=$(mktemp -d /private/tmp/paper-check.XXXXXXXX)
swiftc -swift-version 6 -module-cache-path "${TMPDIR:-/tmp}/daily-swift-cache" macos/TaskStore.swift tests/storage.swift -o "$work/storage"
"$work/storage"
