#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
devices=$(xcrun simctl list devices available -j | python3 -c '
import sys, json, re
runtime = json.load(sys.stdin)["devices"]
phones = [(int(v), d["name"], d["udid"]) for r, group in runtime.items()
          for v in re.findall(r"iOS-(\d+)", r) if int(v) >= 17
          for d in group if d["name"].startswith("iPhone")]
if not phones: sys.exit("Installe un simulateur iPhone iOS 17 ou ultérieur.")
def size(name):
    if "SE" in name or "mini" in name: return 0
    if "Max" in name or "Plus" in name: return 2
    return 1
small = min(phones, key=lambda x: (size(x[1]), -x[0]))
large = max(phones, key=lambda x: (size(x[1]), x[0]))
if size(small[1]) == size(large[1]): sys.exit("Ajoute un simulateur de taille différente (SE ou Pro Max).")
for _,name,identifier in (small,large):
    print(name, file=sys.stderr)
    print(identifier)
')
args=()
while IFS= read -r id; do
    args+=(-destination "platform=iOS Simulator,id=$id")
done <<< "$devices"
xcodebuild test -project Balance.xcodeproj -scheme Balance -configuration Debug \
    "${args[@]}" -parallel-testing-enabled NO -testLanguage fr -testRegion FR
