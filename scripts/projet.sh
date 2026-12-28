#!/bin/bash
# Génère le projet Xcode. XcodeGen vient de sa publication officielle : Homebrew le recompile sur Mac Intel.
set -euo pipefail
outils=${RUNNER_TEMP:-/tmp}
curl -fsSL --retry 3 -o "$outils/xcodegen.zip" https://github.com/yonaskolb/XcodeGen/releases/download/2.49.1/xcodegen.zip
echo "85a9fc411a8d0c1679093b9cd56f6cc4d6b360758eb8a0819cc730e10730f63b  $outils/xcodegen.zip" | shasum -a 256 -c
unzip -qo "$outils/xcodegen.zip" -d "$outils"
"$outils/xcodegen/bin/xcodegen" generate
