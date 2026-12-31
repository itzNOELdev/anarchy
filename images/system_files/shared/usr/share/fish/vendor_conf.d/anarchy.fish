# fish reads this for scripts too.
status is-interactive; or return
set -q ANARCHY_PATH; or set -gx ANARCHY_PATH /usr/share/anarchy
source $ANARCHY_PATH/default/fish/rc.fish
