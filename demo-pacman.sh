#!/usr/bin/env bash
# Pretends to be pacman, for "update.sh --demo": says the same things about the updates in $UPDATE_LIST, but changes nothing.
mapfile -t list < <(jq -r '.list[] | select(.from != "aur") | .name + "-" + .new' "$UPDATE_LIST")
pause=$(awk "BEGIN { print 12 / (${#list[@]} + 1) }")                       # about 12 seconds of installing, however many there are
echo ":: Synchronizing package databases..."; sleep 1
echo; echo "Packages (${#list[@]}) ${list[*]}"; echo
for p in "${list[@]}"; do echo " $p-x86_64 downloading..."; sleep "$(awk "BEGIN { print $pause / 4 }")"; done
n=0; for p in "${list[@]}"; do [[ $DEMO_FAIL && $((++n)) == 4 ]] && { echo "error: this is a pretend failure"; exit 1; }; echo "upgrading ${p%-*-*}..."; sleep "$pause"; done
echo "(1/1) Arming ConditionNeedsUpdate..."; sleep 1
