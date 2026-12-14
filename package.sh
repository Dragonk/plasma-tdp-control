#!/usr/bin/env bash
# Build the distributable .plasmoid archive (Plasma/Applet package).
set -euo pipefail
cd "$(dirname "$0")"
out="${1:-org.deck.tdpcontrol.plasmoid}"
python3 - "$out" <<'EOF'
import os, sys, zipfile
out = sys.argv[1]
root = os.path.join("plasma", "org.deck.tdpcontrol")
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
    for base, _dirs, files in os.walk(root):
        for name in sorted(files):
            path = os.path.join(base, name)
            z.write(path, os.path.relpath(path, root))
print("built", os.path.abspath(out))
EOF
