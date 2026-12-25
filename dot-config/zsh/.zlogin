[ -n "${PROFILE_DEBUG}" ] && echo "running $ZDOTDIR/.zlogin"

# eval order:
# 1. `$ZDOTDIR/.zshenv`
# 2. `$ZDOTDIR/.zprofile`
# 3. `$ZDOTDIR/.zshrc`
# 4. `$ZDOTDIR/.zlogin`

# echo "${USER:-unknown user} is logging in"

if [[ -z "${WAYLAND_DISPLAY}" && "${XDG_VTNR}" == 1 ]]; then
    export QT_QPA_PLATFORM=wayland
    export MOZ_ENABLE_WAYLAND=1
    export LIBVA_DRIVER_NAME=radeonsi
    export SDL_VIDEODRIVER=wayland
    export QT_WAYLAND_DISABLE_WINDOWDECORATION=1
    export _JAVA_AWT_WM_NONREPARENTING=1
    export XCURSOR_THEME=Adwaita
    export XCURSOR_SIZE=48
    #/usr/bin/niri-session

    exec "${ZDOTDIR}/start-niri-systemd.sh"
fi
