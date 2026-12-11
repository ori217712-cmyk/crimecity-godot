#!/bin/bash
# Generate characters: MPFB human -> CMU retarget -> GLB in assets/characters
set -u
T=/home/user/crimecity-godot/tools/blender
OUT=/home/user/crimecity-godot/assets/characters
W=/opt/build/chars; mkdir -p $W
one() {
  local name=$1 seed=$2 sex=$3 role=$4
  blender -b -P $T/gen_human.py -- $seed $W/$name.glb $sex $role > $W/$name.gen.log 2>&1 || { echo "GEN FAIL $name"; return; }
  blender -b $W/$name.blend -P $T/retarget.py -- /opt/assets/bvh $OUT/$name.glb $T/clips.json > $W/$name.ret.log 2>&1 || { echo "RET FAIL $name"; return; }
  echo "OK $name $(du -h $OUT/$name.glb | cut -f1)"
}
one player 7 male civilian &
one police_m 100 male police &
wait
for i in 1 2 3 4 5 6 7 8 9 10 11 12; do
  sex=female; [ $((i % 2)) -eq 0 ] && sex=male
  one ped_$(printf %02d $i) $((i * 13)) $sex civilian &
  [ $((i % 3)) -eq 0 ] && wait
done
wait
