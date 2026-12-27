#!/bin/zsh
# Times the model on a device with a recorded clip: ./time-model.sh <device id> <clip.wav> <output log>
A=com.amongthestones.recado; W=${2:t}
D=(--domain-type appDataContainer --domain-identifier $A)
xcrun devicectl device copy to --device $1 $D --source $2 --destination Documents/$W >/dev/null 2>&1 || { echo "copy failed"; exit 1; }
O=$(xcrun devicectl device process launch --terminate-existing --device $1 -- $A -clip $W 2>&1) || { echo "launch failed"; echo $O | tail -6; exit 1; }
for i in {1..12}; do sleep 3
  xcrun devicectl device copy from --device $1 $D --source Documents/talcual.log --destination $3 >/dev/null 2>&1
  tail -1 $3 2>/dev/null | grep -q "clip done" && break; done
cat $3
