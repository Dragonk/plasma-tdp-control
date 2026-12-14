#!/usr/bin/env bash
# Install the TDP Control Plasma applet and its CLI helper.
#
# Works from a local checkout:
#   ./install.sh            # install
#   ./install.sh uninstall  # remove
set -euo pipefail

ACTION="${1:-install}"
SRC="$(cd "$(dirname "$0")" && pwd)"
APPID="org.deck.tdpcontrol"
PLASMOID_DIR="${HOME}/.local/share/plasma/plasmoids"
BIN_DIR="${HOME}/.local/bin"
UNIT_DIR="${HOME}/.config/systemd/user"

has_plasma() {
    command -v plasmashell >/dev/null 2>&1 || [ -d "${HOME}/.config/plasma" ] || [ -d "${PLASMOID_DIR}" ]
}

restart_plasma() {
    if command -v systemctl >/dev/null 2>&1 && systemctl --user cat plasma-plasmashell.service >/dev/null 2>&1; then
        systemctl --user restart plasma-plasmashell.service 2>/dev/null || true
    elif command -v kquitapp6 >/dev/null 2>&1 && command -v kstart >/dev/null 2>&1; then
        kquitapp6 plasmashell 2>/dev/null || true
        sleep 1
        kstart plasmashell 2>/dev/null || true
    else
        echo "Restart Plasma (or log out and in) to load the applet."
    fi
}

install_files() {
    echo "1/5 Installing the tdpctl CLI helper to ${BIN_DIR}"
    install -d "${BIN_DIR}"
    install -m 755 "${SRC}/bin/tdpctl" "${BIN_DIR}/tdpctl"
    install -m 755 "${SRC}/bin/tdpctl-root" "${BIN_DIR}/tdpctl-root"
    install -m 755 "${SRC}/bin/tdpctl-vdf" "${BIN_DIR}/tdpctl-vdf"

    echo "2/5 Installing systemd user units (restore before Steam + state saver)"
    install -d "${UNIT_DIR}" \
        "${UNIT_DIR}/app-steam@autostart.service.d" \
        "${UNIT_DIR}/steam-launcher.service.d"
    install -m 644 "${SRC}/systemd/tdpctl-restore.service" "${UNIT_DIR}/tdpctl-restore.service"
    install -m 644 "${SRC}/systemd/tdpctl-state.service" "${UNIT_DIR}/tdpctl-state.service"
    install -m 644 "${SRC}/systemd/tdpctl-state.timer" "${UNIT_DIR}/tdpctl-state.timer"
    install -m 644 "${SRC}/systemd/app-steam@autostart.service.d/tdpctl.conf" \
        "${UNIT_DIR}/app-steam@autostart.service.d/tdpctl.conf"
    install -m 644 "${SRC}/systemd/steam-launcher.service.d/tdpctl.conf" \
        "${UNIT_DIR}/steam-launcher.service.d/tdpctl.conf"
    if command -v systemctl >/dev/null 2>&1; then
        systemctl --user daemon-reload >/dev/null 2>&1 || true
        systemctl --user enable tdpctl-restore.service >/dev/null 2>&1 || true
        systemctl --user enable --now tdpctl-state.timer >/dev/null 2>&1 || true
    fi

    if has_plasma; then
        echo "3/5 Installing the Plasma applet to ${PLASMOID_DIR}/${APPID}"
        install -d "${PLASMOID_DIR}"
        rm -rf "${PLASMOID_DIR}/${APPID}"
        cp -a "${SRC}/plasma/${APPID}" "${PLASMOID_DIR}/"

        echo "4/5 Registering the applet in the system tray"
        "${BIN_DIR}/tdpctl" tray-add || echo "WARN: could not register in the tray; enable TDP Control in tray settings."

        echo "5/5 Restarting Plasma shell"
        restart_plasma
    else
        echo "3/5 KDE Plasma not detected; skipping the applet"
        echo "4/5 Skipped"
        echo "5/5 Skipped"
    fi

    echo
    echo "Done."
    echo "  CLI:    ${BIN_DIR}/tdpctl (json | set-profile | set-tdp | ...)"
    echo "  Applet: ${PLASMOID_DIR}/${APPID}"
    echo "  State:  ${HOME}/.config/tdpctl/state (restored before Steam starts)"
}

uninstall_files() {
    echo "1/5 Removing from the system tray"
    "${BIN_DIR}/tdpctl" tray-remove 2>/dev/null || true

    echo "2/5 Removing the applet"
    rm -rf "${PLASMOID_DIR}/${APPID}"

    echo "3/5 Removing the CLI helper"
    rm -f "${BIN_DIR}/tdpctl" "${BIN_DIR}/tdpctl-root" "${BIN_DIR}/tdpctl-vdf"

    echo "4/5 Removing systemd user units"
    if command -v systemctl >/dev/null 2>&1; then
        systemctl --user disable --now tdpctl-state.timer >/dev/null 2>&1 || true
        systemctl --user disable tdpctl-restore.service >/dev/null 2>&1 || true
    fi
    rm -f "${UNIT_DIR}/tdpctl-restore.service" "${UNIT_DIR}/tdpctl-state.service" "${UNIT_DIR}/tdpctl-state.timer"
    rm -f "${UNIT_DIR}/app-steam@autostart.service.d/tdpctl.conf"
    rmdir "${UNIT_DIR}/app-steam@autostart.service.d" 2>/dev/null || true
    rm -f "${UNIT_DIR}/steam-launcher.service.d/tdpctl.conf"
    rmdir "${UNIT_DIR}/steam-launcher.service.d" 2>/dev/null || true
    if command -v systemctl >/dev/null 2>&1; then
        systemctl --user daemon-reload >/dev/null 2>&1 || true
    fi

    echo "5/5 Restarting Plasma shell"
    restart_plasma

    echo "Done."
}

case "${ACTION}" in
    install) install_files ;;
    uninstall) uninstall_files ;;
    *)
        echo "Usage: $0 [install|uninstall]" >&2
        exit 2
        ;;
esac
