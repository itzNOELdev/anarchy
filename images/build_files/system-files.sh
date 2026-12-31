#!/bin/bash
# Lays system_files/ over the image: shared/, then the folder of each part the
# image has.
source /ctx/common.sh

cp -a /ctx/system_files/shared/. /
for part in nvidia dx vx gx ai; do
  if has "$part"; then
    cp -a "/ctx/system_files/$part/." /
  fi
done
