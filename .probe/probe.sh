#!/bin/bash
set -u
OUT=$PWD/probe-out; mkdir -p "$OUT"
R=$PWD/build/DerivedData/Build/Products/Release/Margin.app
D=$PWD/build/DerivedData/Build/Products/Debug/Margin.app
ID=studio.ggrainger.margin
swiftc -O .probe/ax.swift -o /tmp/ax
kill_app(){ pkill -x Margin; sleep 2; }
cost(){ # label
  local p; p=$(pgrep -x Margin); local a b
  a=$(ps -o time= -p $p); sleep "${2:-60}"; b=$(ps -o time= -p $p)
  echo "$1: cpu $a -> $b over ${2:-60}s; rss $(ps -o rss= -p $p) KB; $(footprint $p 2>/dev/null | grep -m1 -i 'footprint')"; }
sw_vers; system_profiler SPDisplaysDataType | head -30
defaults write $ID didFirstOpen -bool YES
echo "== fresh"; open -a "$R"; sleep 12; cost "idle, never opened"
/tmp/ax toggle; sleep 3; cost "idle, after opening 8 times"
for s in lists notes search settings home; do open "margin://$s"; sleep 1.5; done; /tmp/ax key 53; sleep 1; /tmp/ax key 53; sleep 3; cost "idle, after visiting every page"
kill_app
DB="$HOME/Library/Application Support/Margin/margin.sqlite"; ls -la "$DB"
sqlite3 "$DB" "
WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i<${NOTES:-1000})
INSERT INTO note(id,createdAt,updatedAt,title,body,pinned,sortKey) SELECT randomblob(16),'2026-10-01 10:00:00.000',strftime('%Y-%m-%d %H:%M:%f','2026-12-01','-'||i||' minutes'),'Note number '||i,'Some text for note '||i||char(10)||'- one'||char(10)||'- two'||char(10)||replace(hex(zeroblob(200)),'00','word '),0,'a'||printf('%05d',i) FROM n;
WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i<200)
INSERT INTO item(id,createdAt,updatedAt,listId,kind,text,sortKey,state,source) SELECT randomblob(16),'2026-10-01 10:00:00.000','2026-10-01 10:00:00.000',(SELECT id FROM list ORDER BY sortKey LIMIT 1),'task','Task number '||i,'a'||printf('%05d',i),'open','user' FROM n;
SELECT count(*) FROM note; SELECT count(*) FROM item;"
echo "== big"; open -a "$R"; sleep 12; cost "big idle" 30
/tmp/ax toggle
for s in notes home lists; do for k in 1 2; do p=$(pgrep -x Margin); a=$(ps -o time= -p $p); open "margin://$s"; sleep 8; echo "big page $s: cpu $a -> $(ps -o time= -p $p)"; done; done
screencapture -x "$OUT/big-lists.png"
/tmp/ax key 53; sleep 1; /tmp/ax key 53; sleep 5; cost "big idle after pages" 30
log show --last 15m --signpost --predicate 'subsystem == "studio.ggrainger.margin" AND category == "panel"' --style compact | grep -i "open to" | cut -c1-150
log show --last 15m --predicate 'subsystem == "studio.ggrainger.margin"' --style compact | tail -20
kill_app
echo "== sample data, pages"
for s in home lists notes search settings; do
  open -a "$D" --args -MarginSampleData YES -MarginOpenOnLaunch YES; sleep 6; open "margin://$s"; sleep 3
  screencapture -x "$OUT/$s.png"; echo "##### $s"; /tmp/ax dump > "$OUT/$s.txt"; wc -l "$OUT/$s.txt"
  if [ $s = home ]; then cost "home open, untouched" 30; fi
  [ -f .probe/extra-$s.sh ] && bash .probe/extra-$s.sh "$OUT"
  kill_app; done
open -a "$D" --args -MarginSampleData YES; sleep 6; screencapture -x "$OUT/closed.png"; /tmp/ax dump > "$OUT/closed.txt"; kill_app
if defaults write com.apple.universalaccess increaseContrast -bool true; then
 open -a "$D" --args -MarginSampleData YES -MarginOpenOnLaunch YES; sleep 6; screencapture -x "$OUT/contrast.png"; kill_app; fi
