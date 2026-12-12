#!/usr/bin/env bash
set -e

# Pre-create X11 Unix socket directory to avoid Xvnc non-root mkdir warning
mkdir -p /tmp/.X11-unix
chmod 1777 /tmp/.X11-unix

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

# Ensure browser user directories exist with correct ownership without unconditionally recursing large profiles
BROWSER_UID=$(id -u browser)
mkdir -p /home/browser/.config
for dir in /home/browser/.config /home/browser/.config/chromium /home/browser/.config/mozilla /home/browser/.config/openbox; do
    if [ -d "$dir" ] && [ "$(stat -c %u "$dir")" != "$BROWSER_UID" ]; then
        chown -R browser:browser "$dir"
    fi
done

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

# Configure Chromium sandbox globally via /etc/chromium.d/ based on CAP_SYS_ADMIN
CAP_EFF_HEX=$(awk '/^CapEff:/ {print $2}' /proc/self/status)
CAP_EFF=$((16#${CAP_EFF_HEX}))

if [ -d /etc/chromium.d ]; then
    if (( CAP_EFF & 0x200000 )); then
        echo "Container has SYS_ADMIN capability, enabling Chromium sandbox"
        rm -f /etc/chromium.d/99-container-sandbox
    else
        echo "Container does not have SYS_ADMIN capability, adding --no-sandbox via /etc/chromium.d/99-container-sandbox"
        cat <<'EOF' > /etc/chromium.d/99-container-sandbox
# Managed by base_entrypoint.sh when CAP_SYS_ADMIN is absent
export CHROMIUM_FLAGS="$CHROMIUM_FLAGS --no-sandbox"
EOF
        chmod 644 /etc/chromium.d/99-container-sandbox
    fi
fi

# Start Supervisor
exec supervisord -c /etc/supervisor.d/supervisord.conf
