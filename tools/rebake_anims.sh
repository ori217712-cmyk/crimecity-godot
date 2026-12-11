#!/bin/bash
T=/home/user/crimecity-godot/tools/blender
OUT=/home/user/crimecity-godot/assets/characters
W=${CHAR_BLENDS:-/opt/build/chars}
one() { blender -b $W/$1.blend -P $T/retarget.py -- /opt/assets/bvh $OUT/$1.glb $T/clips.json > $W/$1.ret.log 2>&1 && echo "OK $1" || echo "FAIL $1"; }
names="player police_m ped_01 ped_02 ped_03 ped_04 ped_05 ped_06 ped_07 ped_08 ped_09 ped_10 ped_11 ped_12"
n=0
for x in $names; do one $x & n=$((n+1)); [ $((n % 3)) -eq 0 ] && wait; done; wait
