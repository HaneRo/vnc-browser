#!/usr/bin/env bash
set -e

# Add password to vnc options
if [ -n "${VNC_PASSWORD}" ]; then
    mkdir -p /home/browser/.vnc
    (umask 077; printf '%s\n' "${VNC_PASSWORD}" | vncpasswd -f > /home/browser/.vnc/passwd)
    chmod 600 /home/browser/.vnc/passwd
    chown -R browser:browser /home/browser/.vnc
    export VNC_OPTIONS="${VNC_OPTIONS} -SecurityTypes VncAuth -PasswordFile /home/browser/.vnc/passwd"
else
    export VNC_OPTIONS="${VNC_OPTIONS} -SecurityTypes None"
fi

# Ensure browser user directories exist with correct permissions
mkdir -p /home/browser/.config
chown -R browser:browser /home/browser/.config

# Print current VNC info
echo "Current VNC info:"
echo "-----------------"
echo "VNC Screen: ${VNC_SCREEN}"
echo "VNC Display: ${VNC_DISPLAY}"
echo "VNC resolution: ${VNC_RESOLUTION}"
if [ -n "${VNC_PASSWORD}" ]; then
    echo "VNC password: configured"
else
    echo "VNC password: not configured (authentication disabled)"
fi
echo "VNC Port: ${VNC_PORT}"
echo "NOVNC Websockify Port: ${NOVNC_WEBSOCKIFY_PORT}"

# Print other container's info
echo "-----------------"
echo "Other Info:"
echo "-----------------"
echo "Lang: ${LANG}"
echo "LC All: ${LC_ALL}"
echo "Customize active: ${CUSTOMIZE}"
echo "Custom entrypoints dir: ${CUSTOM_ENTRYPOINTS_DIR}"
echo "Autostart browser: ${AUTO_START_BROWSER}"
echo "Homepage website URL: ${STARTING_WEBSITE_URL}"
echo "Autostart xterm: ${AUTO_START_XTERM}"
echo "-----------------"

# Check if container has SYS_ADMIN capability
CAP_EFF_HEX=$(awk '/^CapEff:/ {print $2}' /proc/self/status)
CAP_EFF=$((16#${CAP_EFF_HEX}))
OPENBOX_MENU_FILES=("/home/browser/.config/openbox/menu.xml" "/etc/xdg/openbox/menu.xml")

if (( CAP_EFF & 0x200000 )); then
    echo "Container has SYS_ADMIN capability, removing --no-sandbox from chromium.conf and Openbox menu"
    sed -i 's/--no-sandbox//g' /app/conf.d/chromium.conf || true
    for menu_file in "${OPENBOX_MENU_FILES[@]}"; do
        if [ -f "${menu_file}" ]; then
            echo "Patching Openbox menu: ${menu_file}"
            sed -i 's/--no-sandbox//g' "${menu_file}"
        fi
    done
else
    echo "Container does not have SYS_ADMIN capability, ensuring --no-sandbox is present in chromium.conf and Openbox menu"
    if ! grep -q -- '--no-sandbox' /app/conf.d/chromium.conf 2>/dev/null; then
        sed -i 's#\(/usr/bin/chromium\)#\1 --no-sandbox#' /app/conf.d/chromium.conf
    fi
    for menu_file in "${OPENBOX_MENU_FILES[@]}"; do
        if [ -f "${menu_file}" ]; then
            if grep -q '/usr/bin/chromium' "${menu_file}" && ! grep -q -- '--no-sandbox' "${menu_file}"; then
                echo "Adding --no-sandbox to Chromium launcher in ${menu_file}"
                sed -i -E 's#(/usr/bin/chromium)([^<]*)#\1 --no-sandbox\2#g' "${menu_file}"
            fi
        fi
    done
fi

# Start Supervisor
exec supervisord -c /etc/supervisor.d/supervisord.conf
