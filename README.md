# Live bar
My top bar for Hyprland, made with Quickshell. Start it with `bars live`; it starts at login through `~/.config/hypr/custom.lua`.
- `shell.qml`: everything on the bar
- `Mixer.qml`: the volume mixer under the volume icon
- `UpdatePanel.qml`: the update list under the update icon (`updates.sh` finds them, `update.sh` installs them)
- `updater/`: the update screen, a separate window that follows pacman. Try it with `./update.sh --demo` (installs nothing)
- `changes.py`: finds what changed in each project's code (saved in `~/.cache/livebar/changes`)
- `UpdateDetails.qml`: what opens when you click an update (`info.py` looks it up)
- `Hero.qml`: the picture at the top of the update panel
- `DropPanel.qml`: the dropdown window both of those use
- `Ring.qml`: the CPU, GPU and memory rings
- `Bell.qml`: the notification bell
- `Roll.qml`: text that rolls when it changes (clock, song title)
- `Beat.qml`: the bars that jump with the music, fed by `beats.py`
- `stats.sh`: feeds the rings every 2 seconds
