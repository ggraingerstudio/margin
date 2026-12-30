#!/bin/bash
# Same opening test on main and on this branch, Debug builds.
ID=studio.ggrainger.margin; swiftc -O .probe/ax.swift -o /tmp/ax; defaults write $ID didFirstOpen -bool YES
git fetch -q --depth 1 origin main && git worktree add -q /tmp/main FETCH_HEAD
(cd /tmp/main && make project && xcodebuild build -project Margin.xcodeproj -scheme Margin -configuration Debug -destination 'platform=macOS' -derivedDataPath build/DerivedData CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= 2>&1 | grep -E 'error:|BUILD')
for app in /tmp/main $PWD; do echo "== $app"; open -a $app/build/DerivedData/Build/Products/Debug/Margin.app; sleep 6; /tmp/ax toggle; pkill -x Margin; sleep 2; done
