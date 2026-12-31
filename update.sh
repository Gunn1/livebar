#!/usr/bin/env bash
# Installs updates. The bar's update panel runs this in a terminal; a separate window (updater/) shows it nicely.
#   update.sh            the real thing
#   update.sh --demo     looks the same, installs nothing (DEMO_LIST=file.json: pretend with another list)
# Arch packages install without questions (pacman picks its own defaults, and stops if packages conflict).
# AUR packages go through yay as usual, because those are worth reading before you say yes.
# pacman runs here, not in the window, so closing the window can't hurt it.
here=$(dirname "$(readlink -f "$0")")
work=$(mktemp -d --tmpdir livebar-update.XXXXXX); log=$work/log; : > "$log"
hex=$(cat ~/.config/ml4w/colors/primary 2>/dev/null); [[ $hex =~ ^#[0-9a-fA-F]{6}$ ]] || hex=#a4c9fe
accent=$(printf '\e[38;2;%d;%d;%dm' "0x${hex:1:2}" "0x${hex:3:2}" "0x${hex:5:2}")
faint=$'\e[2m' bold=$'\e[1m' off=$'\e[0m'
demo=; [[ $1 == --demo ]] && demo=1

clear
printf '\n  %s%sSystem update%s%s\n\n' "$bold" "$accent" "$off" "${demo:+  (demo: nothing is installed)}"
if [[ $DEMO_LIST && $demo ]]; then cp "$DEMO_LIST" "$work/list.json"; else "$here/updates.sh" > "$work/list.json"; fi
export UPDATE_LOG=$log UPDATE_LIST=$work/list.json

code=0
if [[ $demo ]] || sudo -p "  Password: " -v; then
    setsid qs -p "$here/updater" > "$work/window" 2>&1 < /dev/null &
    echo "  Installing. Keep this terminal open until it's done."
    trap : INT                                       # Ctrl+C goes to pacman, which stops at a safe point
    if [[ $demo ]]; then "$here/demo-pacman.sh" > "$log" 2>&1
    else LC_ALL=C sudo -n pacman -Syu --noconfirm --noprogressbar --color never > "$log" 2>&1 < /dev/null; fi       # LC_ALL: the window reads the English messages
    code=$?; echo "@@exit $code" >> "$log"
    trap - INT
    if (( code )); then
        printf '\n%s  Last lines from pacman:%s\n' "$faint" "$off"; tail -n 13 "$log" | head -n 12 | sed 's/^/  /'
        printf '\n  Everything it said: %s\n' "$log"
        [[ $demo ]] || { echo; gum confirm --selected.background="$hex" "Try again the normal way, with questions?" && { code=0; yay -Syu || code=1; }; }
    else
        grep -E '^warning: .*\.pac(new|save)' "$log" | sed 's/^/  /'
        if [[ ! $demo && -n $(yay -Qua 2>/dev/null) ]]; then printf '\n  %sAUR packages%s\n\n' "$bold" "$off"; yay -Sua || code=1; fi
    fi
else code=1; fi
if [[ ! $demo ]]; then
    if command -v flatpak > /dev/null; then printf '\n  %sFlatpak apps%s\n\n' "$bold" "$off"; flatpak update || code=1; fi
    qs -p "$here" ipc call bar checkUpdates > /dev/null 2>&1
fi
echo
if (( code )); then echo "  Something was cancelled or didn't finish. Read the lines above."; else echo "  ${accent}${bold}All done.${off} You can close this and keep the window open."; fi
while read -rt .1 -n 1000; do :; done                # forget keys pressed meanwhile
read -rp "  Press Enter to close this terminal."
(( code )) || rm -rf "$work"
