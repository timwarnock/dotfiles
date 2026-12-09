#!/bin/bash
#
# crontab, if idle for over 30 minutes then turn off display (check every 5 minutes)
# */5 * * * * ~/bin/display.sh screensave 30 >~/bin/.display.screensave.log 2>&1
#
# Ubuntu 24.04 is Wayland + PipeWire. xprintidle, xset dpms, and pacmd do not
# work there. Idle time and display power go through mutter on the user bus.
# Audio goes through pactl (PipeWire reports "Corked:", not "State: RUNNING").
#
export XDG_RUNTIME_DIR=/run/user/$(id -u)

#
# get the idle time
LASTON=~/bin/.display.sh.laston
idle_ms=$(busctl --user call org.gnome.Mutter.IdleMonitor \
  /org/gnome/Mutter/IdleMonitor/Core \
  org.gnome.Mutter.IdleMonitor GetIdletime 2>/dev/null | awk '{print $2}')
if [[ -z "$idle_ms" ]]; then
  idle_ms=$(xprintidle 2>/dev/null)
fi
idleS=$(( ${idle_ms:-0} / 1000 ))
idleM=$(( idleS / 60 ))
## if LASTON file exists, use that only if it's smaller than the idle timer
if [[ -e "$LASTON" ]]; then
  lastonS=$(( $(date +"%s") - $(cat "$LASTON") ))
  if [[ $lastonS -lt $idleS ]]; then
    idleS=$lastonS
    idleM=$(( lastonS / 60 ))
  fi
fi


#
# check if any audio is playing
IS_AUDIO="Off"
if pactl list sink-inputs 2>/dev/null | grep -q '^[[:space:]]*Corked: no$'; then
  IS_AUDIO="On"
fi

# Mutter PowerSaveMode: 0 = on, 3 = off. Works on Wayland and on X11.
display_set() {
  local mode=$1
  if busctl --user set-property org.gnome.Mutter.DisplayConfig \
      /org/gnome/Mutter/DisplayConfig \
      org.gnome.Mutter.DisplayConfig PowerSaveMode i "$mode"; then
    return 0
  fi
  : "${DISPLAY:=:0}"
  export DISPLAY
  if [[ "$mode" -eq 0 ]]; then
    xset -display "$DISPLAY" dpms force on
  else
    xset -display "$DISPLAY" dpms force off
  fi
}


#
# if idle too long, shut off screen IFF no audio is playing
if [ $# -eq 2 -a "$1" == "screensave" ]; then
  screenM=$2
  if [ "$idleM" -ge "$screenM" -a "$IS_AUDIO" == "Off" ]; then
    display_set 3
    rm -rf $LASTON
  else
    echo "not going to screensave. Audio: $IS_AUDIO  Idle: $idleM minutes"
  fi
#
# force display OFF
elif [ $# -eq 1 -a "$1" == "off" ]; then
  display_set 3
  rm -rf $LASTON
# force display ON
elif [ $# -eq 1 -a "$1" == "on" ]; then
  echo $(date +"%s") >$LASTON
  display_set 0
#
# print the idle time in minutes
elif [ $# -eq 1 -a "$1" == "-m" ]; then
  echo $idleM
#
# just print the idle time
else
  printf "Audio: %s  Idle: %dm%02ds\n" $IS_AUDIO $idleM $((idleS % 60))
fi
