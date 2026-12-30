#!/bin/bash
# Does typing survive quitting and kill -9?
set -u
D=$PWD/build/DerivedData/Build/Products/Debug/Margin.app; ID=studio.ggrainger.margin
OUT=$PWD/probe-out; mkdir -p "$OUT"
[ -x /tmp/ax ] || swiftc -O .probe/ax.swift -o /tmp/ax
DB="$HOME/Library/Application Support/Margin/margin.sqlite"; TODAY=00000000-0000-4000-8000-000000000001
q(){ sqlite3 "$DB" "$1"; }
start(){ open -a "$D"; sleep 6; }
defaults write $ID didFirstOpen -bool YES
show(){ echo "-- $1"; q "select 'item', text, notes from item where deletedAt is null order by createdAt; select 'note', title, body from note where deletedAt is null order by createdAt;"; defaults read $ID 2>/dev/null | grep -A3 draft; }
for rm in false true; do
echo "===== Reduce Motion: $rm"; defaults write com.apple.universalaccess reduceMotion -bool $rm 2>&1
start; open margin://home; sleep 2; /tmp/ax type "Seed $rm"; /tmp/ax key 36; sleep 1
open margin://list/$TODAY; sleep 2; /tmp/ax key 125; sleep .4; /tmp/ax key 36; sleep .5; screencapture -x "$OUT/row-$rm.png"
/tmp/ax type " edited"; /tmp/ax quit; show "row, quit at once"
start; open margin://list/$TODAY; sleep 2; /tmp/ax key 125; sleep .4; /tmp/ax key 36; sleep .5; /tmp/ax type " crash"; sleep .5; pkill -9 -x Margin; sleep 1; show "row, kill -9 after 0.5 s"
start; open margin://home; sleep 2; /tmp/ax type "half a thought"; /tmp/ax quit; show "Home field, quit"
start; open margin://home; sleep 2; screencapture -x "$OUT/home-draft-$rm.png"; /tmp/ax dump | grep -m3 -i "TextField"; /tmp/ax key 0 100000; /tmp/ax key 51; sleep .6
open margin://notes; sleep 1; /tmp/ax key 45 100000; sleep 1; /tmp/ax type "Title $rm"; /tmp/ax key 36; sleep .5; /tmp/ax type "body text"; /tmp/ax quit; show "note, quit at once"
start; open margin://list/$TODAY; sleep 2; /tmp/ax key 125; sleep .4; /tmp/ax key 36; sleep .5; /tmp/ax type "abc"; sleep .8; /tmp/ax type "def"; sleep .8; /tmp/ax key 53; sleep .5; show "row, saved in parts"
/tmp/ax key 6 100000; sleep 1; show "after one undo"; /tmp/ax quit
done
defaults delete com.apple.universalaccess reduceMotion 2>/dev/null; true
