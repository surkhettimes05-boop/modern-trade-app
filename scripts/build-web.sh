#!/usr/bin/env bash
set -euo pipefail

sdk_dir="$(mktemp -d)/flutter"
git clone --quiet --depth 1 --branch 3.47.7 https://github.com/flutter/flutter.git "$sdk_dir"
"$sdk_dir/bin/flutter" pub get
"$sdk_dir/bin/flutter" build web --release
