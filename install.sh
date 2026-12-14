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
    echo "1/4 Installing the tdpctl CLI helper to ${BIN_DIR}"
    install -d "${BIN_DIR}"
    install -m 755 "${SRC}/bin/tdpctl" "${BIN_DIR}/tdpctl"
    install -m 755 "${SRC}/bin/tdpctl-root" "${BIN_DIR}/tdpctl-root"
    install -m 755 "${SRC}/bin/tdpctl-vdf" "${BIN_DIR}/tdpctl-vdf"

    if has_plasma; then
        echo "2/4 Installing the Plasma applet to ${PLASMOID_DIR}/${APPID}"
        install -d "${PLASMOID_DIR}"
        rm -rf "${PLASMOID_DIR}/${APPID}"
        cp -a "${SRC}/plasma/${APPID}" "${PLASMOID_DIR}/"

        echo "3/4 Registering the applet in the system tray"
        "${BIN_DIR}/tdpctl" tray-add || echo "WARN: could not register in the tray; enable TDP Control in tray settings."

        echo "4/4 Restarting Plasma shell"
        restart_plasma
    else
        echo "2/4 KDE Plasma not detected; skipping the applet"
        echo "3/4 Skipped"
        echo "4/4 Skipped"
    fi

    echo
    echo "Done."
    echo "  CLI:    ${BIN_DIR}/tdpctl (json | set-profile | set-tdp | ...)"
    echo "  Applet: ${PLASMOID_DIR}/${APPID}"
}

uninstall_files() {
    echo "1/4 Removing from the system tray"
    "${BIN_DIR}/tdpctl" tray-remove 2>/dev/null || true

    echo "2/4 Removing the applet"
    rm -rf "${PLASMOID_DIR}/${APPID}"

    echo "3/4 Removing the CLI helper"
    rm -f "${BIN_DIR}/tdpctl" "${BIN_DIR}/tdpctl-root" "${BIN_DIR}/tdpctl-vdf"

    echo "4/4 Restarting Plasma shell"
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
