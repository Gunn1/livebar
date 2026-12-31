#!/usr/bin/env bash
# Lists waiting updates as JSON for the bar. Only looks: installs nothing and needs no password.
repo=$(checkupdates 2>/dev/null); code=$?          # 0: some, 2: none, anything else: it couldn't check
(( code == 0 || code == 2 )) || { echo '{"error": true, "list": []}'; exit; }
aur=$(yay -Qua 2>/dev/null)
# Lines look like: name old -> new
{ sed '/./s/$/\trepo/' <<< "$repo"; sed '/./s/$/\taur/' <<< "$aur"; } | jq -Rnc '
  {error: false, list: [inputs | capture("^(?<name>\\S+) (?<old>\\S+) -> (?<new>\\S+).*\t(?<from>\\w+)$")
    | .restart = (.name | test("^(linux(-lts|-zen|-hardened)?|linux-firmware.*|amd-ucode|systemd|glibc|mesa|hyprland)$"))]}'
