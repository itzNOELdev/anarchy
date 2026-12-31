# shellcheck shell=bash
# The date everything in an image carries, so that the same packages and the same
# commit make the same image whenever it is built, and nobody downloads what
# hasn't changed. rpm, dnf, dracut, fontconfig and shadow go by it for what they
# write, and images/rechunk for the files' own dates, which an installed system
# doesn't keep. It must be before the build, as it is the newest a file may be, but
# not 1970: to shadow that is an expired password, and chunkah rates by it how
# often a package changes. Another day makes everything new once.
export SOURCE_DATE_EPOCH=1798675200 # 31 December 2026
