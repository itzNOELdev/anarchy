#!/bin/bash
# Last: gives what the build made or changed its date (date.sh). chunkah does so
# too, but lets what shares a layer with a newer package keep a later one, such as
# the hour Fedora built its image.
source /ctx/common.sh
set +x

find / -xdev \( -path /ctx -o -path /dev -o -path /proc -o -path /sys -o -path /run -o -path /tmp \
  -o -path /etc/hosts -o -path /etc/resolv.conf -o -path /etc/hostname \) -prune -o \
  -newermt "@$SOURCE_DATE_EPOCH" -printf '%y %p\t%Ts\n' | sort >/tmp/newer
# A file as its package dated it keeps that date.
rpm -qa --qf '[%{FILENAMES}\t%{FILEMTIMES}\n]' | sort -u >/tmp/packaged
{
  sed -n 's/^d //p' /tmp/newer
  comm -23 <(sed -n 's/^[^d] //p' /tmp/newer | sort) /tmp/packaged
} | cut -f 1 | xargs -r -d '\n' touch --no-create --no-dereference --date "@$SOURCE_DATE_EPOCH"
rm /tmp/newer /tmp/packaged

# Only now: fontconfig writes no cache for a folder newer than the build's date,
# and says nothing. Without one, every first login reads all the fonts again,
# which takes seconds.
fonts=/usr/lib/fontconfig/cache
fc-cache -f /usr/share/fonts
compgen -G "$fonts/*.cache-*" >/dev/null || { echo "settle.sh: the font cache is empty" >&2; exit 1; }
find "$fonts" -exec touch --no-dereference --date "@$SOURCE_DATE_EPOCH" {} +
