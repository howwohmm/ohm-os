#!/bin/bash
# ohm os startup — runs inside sway on login

# start pipewire (audio)
pipewire &
wireplumber &

sleep 1

# workspace 1: terminal
swaymsg "workspace 1:code"
foot &

sleep 1

# workspace 2: obsidian
swaymsg "workspace 2:notes"
obsidian &

sleep 2

# workspace 3: notion
swaymsg "workspace 3:web"
firefox --new-window "https://notion.so" &

sleep 1

# back to code
swaymsg "workspace 1:code"
