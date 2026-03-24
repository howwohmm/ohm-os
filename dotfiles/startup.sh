#!/bin/bash
# ohm os startup — launches the three core apps

# workspace 1: claude code terminal
swaymsg "workspace 1:code"
foot -e zsh -c 'echo "ohm os ready. type claude to start." && exec zsh' &

sleep 1

# workspace 2: obsidian
swaymsg "workspace 2:notes"
obsidian &

sleep 2

# workspace 3: notion via firefox
swaymsg "workspace 3:web"
firefox --new-window "https://notion.so" &

sleep 1

# return to code workspace
swaymsg "workspace 1:code"
