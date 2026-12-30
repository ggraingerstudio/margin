#!/bin/bash
set -u
D=$PWD/build/DerivedData/Build/Products/Debug/Margin.app; ID=studio.ggrainger.margin
OUT=$PWD/probe-out; mkdir -p "$OUT"; swiftc -O .probe/ax.swift -o /tmp/ax
DB="$HOME/Library/Application Support/Margin/margin.sqlite"; TODAY=00000000-0000-4000-8000-000000000001
start(){ open -a "$D"; sleep 4; }
show(){ echo "-- $1"; sqlite3 "$DB" "select 'item', text, notes from item where deletedAt is null order by createdAt; select 'note', title, replace(body,char(10),'|') from note where deletedAt is null order by createdAt;"; defaults read $ID 2>/dev/null | grep -A3 draft; }
row(){ open margin://list/$TODAY; /tmp/ax focus Task "$1"; /tmp/ax focused; }
defaults write $ID didFirstOpen -bool YES
for rm in false true; do
echo "===== Reduce Motion: $rm"; defaults write com.apple.universalaccess reduceMotion -bool $rm 2>&1
start; open margin://home; for i in 1 2 3 4 5 6 7 8; do sleep .25; /tmp/ax focused; done
/tmp/ax focus "Add a to-do"; /tmp/ax type "Seed$rm"; /tmp/ax key 36; sleep 1; show seeded
row "Seed$rm"; /tmp/ax type " one"; /tmp/ax quit; show "WANT 'Seed$rm one' (quit at once)"
start; row "Seed$rm"; /tmp/ax type " two"; /tmp/ax focused; sleep .5; pkill -9 -x Margin; sleep 1; show "WANT 'Seed$rm one two' (kill -9 after 0.5 s)"
start; row "Seed$rm"; /tmp/ax type "A"; sleep .8; /tmp/ax type "B"; sleep .8; /tmp/ax key 53; sleep .6; show "WANT ...AB"; /tmp/ax key 6 100000; sleep 1; show "WANT no AB after one undo"
/tmp/ax key 53; sleep 1
row "Seed$rm"; for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do /tmp/ax key 51; sleep .1; done; /tmp/ax focused; sleep .5
/tmp/ax key 53; sleep 1; show "emptied slowly, then Esc: WANT 'Seed$rm one two'"
/tmp/ax quit
start; open margin://home; /tmp/ax focus "Add a to-do"; /tmp/ax type "half $rm"; /tmp/ax quit; show "WANT draft.capture 'half $rm'"
start; open margin://home; sleep 2; /tmp/ax focused; /tmp/ax quit
start; open margin://list/$TODAY; /tmp/ax focus "Add a task"; /tmp/ax type "later $rm"; sleep .5; pkill -9 -x Margin; sleep 1; show "WANT draft.newTasks 'later $rm' (kill -9)"
start; open margin://notes; sleep 2; /tmp/ax key 45 100000; sleep 2; /tmp/ax focused; /tmp/ax type "Title $rm"; sleep .3; /tmp/ax key 36; sleep 1; /tmp/ax type "body text"; /tmp/ax quit; show "WANT note 'Title $rm' with body"
done
defaults delete com.apple.universalaccess reduceMotion 2>/dev/null; true
