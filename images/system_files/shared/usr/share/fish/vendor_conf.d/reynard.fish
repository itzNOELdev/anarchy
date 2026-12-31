# fish reads this for scripts too.
status is-interactive; or return
set -q REYNARD_PATH; or set -gx REYNARD_PATH /usr/share/reynard
source $REYNARD_PATH/default/fish/rc.fish
