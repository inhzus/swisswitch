#!/usr/bin/env bash
# Forgets the Accessibility grant of the dev build (io.zunish.Swisswitch.dev), to test
# onboarding again. The release app's grant is left alone.
set -euo pipefail
tccutil reset Accessibility io.zunish.Swisswitch.dev
