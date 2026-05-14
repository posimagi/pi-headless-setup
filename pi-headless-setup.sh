#!/usr/bin/env bash
# =============================================================================
# Raspberry Pi Headless Setup Script
# Creates: ssh, wpa_supplicant.conf, userconf.txt
#
# Compatibility:
#   - Raspberry Pi OS Bullseye (11) and earlier: all three files work as-is.
#   - Raspberry Pi OS Bookworm (12) and later: wpa_supplicant.conf is NOT
#     picked up automatically (the OS switched to NetworkManager). Use the
#     Raspberry Pi Imager's "OS Customisation" panel for WiFi on Bookworm,
#     or manually add a NetworkManager connection profile after first boot.
#     The ssh and userconf.txt files still work on Bookworm.
# =============================================================================

set -euo pipefail

# --------------------------------------------------------------------------- #
# Helpers
# --------------------------------------------------------------------------- #
info()    { printf '\033[1;34m[INFO]\033[0m  %s\n' "$*"; }
success() { printf '\033[1;32m[OK]\033[0m    %s\n' "$*"; }
warn()    { printf '\033[1;33m[WARN]\033[0m  %s\n' "$*"; }
die()     { printf '\033[1;31m[ERROR]\033[0m %s\n' "$*" >&2; exit 1; }

prompt_nonempty() {
    # prompt_nonempty <var_name> <prompt_text>
    local __var="$1"
    local __prompt="$2"
    local __val=""
    while [[ -z "$__val" ]]; do
        read -rp "$__prompt" __val
        [[ -z "$__val" ]] && warn "Value cannot be empty. Please try again."
    done
    printf -v "$__var" '%s' "$__val"
}

prompt_secret() {
    # prompt_secret <var_name> <prompt_text>
    local __var="$1"
    local __prompt="$2"
    local __val=""
    while [[ -z "$__val" ]]; do
        read -rsp "$__prompt" __val
        echo   # newline after hidden input
        [[ -z "$__val" ]] && warn "Value cannot be empty. Please try again."
    done
    printf -v "$__var" '%s' "$__val"
}

# --------------------------------------------------------------------------- #
# Determine output directory
# --------------------------------------------------------------------------- #
echo
echo "============================================="
echo " Raspberry Pi Headless Setup File Generator "
echo "============================================="
echo

info "Files will be written to a directory you specify (e.g. the mounted"
info "boot partition of your SD card, or a local folder)."
echo
read -rp "Output directory [default: ./rpi-boot]: " OUTPUT_DIR
OUTPUT_DIR="${OUTPUT_DIR:-./rpi-boot}"

# Expand ~ if present
OUTPUT_DIR="${OUTPUT_DIR/#\~/$HOME}"

if [[ ! -d "$OUTPUT_DIR" ]]; then
    read -rp "Directory '$OUTPUT_DIR' does not exist. Create it? [Y/n] " CREATE_DIR
    CREATE_DIR="${CREATE_DIR:-Y}"
    if [[ "$CREATE_DIR" =~ ^[Yy]$ ]]; then
        mkdir -p "$OUTPUT_DIR"
        success "Created directory: $OUTPUT_DIR"
    else
        die "Output directory does not exist. Aborting."
    fi
fi

# --------------------------------------------------------------------------- #
# 1. ssh  (empty file)
# --------------------------------------------------------------------------- #
echo
info "--- Step 1/3: ssh ---"
touch "$OUTPUT_DIR/ssh"
success "Created: $OUTPUT_DIR/ssh  (empty file — enables SSH on first boot)"

# --------------------------------------------------------------------------- #
# 2. wpa_supplicant.conf
# --------------------------------------------------------------------------- #
echo
info "--- Step 2/3: wpa_supplicant.conf ---"
warn "NOTE: wpa_supplicant.conf is only auto-applied on Bullseye (Pi OS 11)"
warn "and earlier. Bookworm (Pi OS 12+) uses NetworkManager instead."
echo

prompt_nonempty WIFI_SSID     "WiFi network name (SSID): "
prompt_secret   WIFI_PASSWORD "WiFi password: "

# Country code
read -rp "WiFi country code [default: US]: " WIFI_COUNTRY
WIFI_COUNTRY="${WIFI_COUNTRY:-US}"
WIFI_COUNTRY="${WIFI_COUNTRY^^}"   # uppercase

cat > "$OUTPUT_DIR/wpa_supplicant.conf" <<EOF
country=${WIFI_COUNTRY}
ctrl_interface=DIR=/var/run/wpa_supplicant GROUP=netdev
update_config=1

network={
    ssid="${WIFI_SSID}"
    psk="${WIFI_PASSWORD}"
    key_mgmt=WPA-PSK
}
EOF

success "Created: $OUTPUT_DIR/wpa_supplicant.conf"

# --------------------------------------------------------------------------- #
# 3. userconf.txt
# --------------------------------------------------------------------------- #
echo
info "--- Step 3/3: userconf.txt ---"
echo

prompt_nonempty PI_USER "Username for the Pi account: "
prompt_secret   PI_PASS "Password for '$PI_USER': "

# Verify openssl is available
if ! command -v openssl &>/dev/null; then
    die "openssl is not installed or not in PATH. Cannot hash password."
fi

# Generate SHA-512 hash (openssl passwd -6)
HASHED_PASS="$(openssl passwd -6 "$PI_PASS")"

printf '%s:%s\n' "$PI_USER" "$HASHED_PASS" > "$OUTPUT_DIR/userconf.txt"

success "Created: $OUTPUT_DIR/userconf.txt  (password stored as SHA-512 hash)"

# --------------------------------------------------------------------------- #
# Summary
# --------------------------------------------------------------------------- #
echo
echo "============================================="
echo " Done! Files written to: $OUTPUT_DIR"
echo "============================================="
echo
printf '  %-30s %s\n' "ssh"                  "enables SSH daemon on first boot"
printf '  %-30s %s\n' "wpa_supplicant.conf"  "WiFi credentials (Bullseye and earlier)"
printf '  %-30s %s\n' "userconf.txt"         "user account: $PI_USER"
echo
info "Next steps:"
info "  1. Copy all three files to the /boot (or /bootfs) partition of your SD card."
info "  2. Insert the SD card into your Pi and power it on."
info "  3. After ~60 seconds, SSH in:  ssh ${PI_USER}@<pi-ip-address>"
echo
warn "Security reminder: wpa_supplicant.conf stores your WiFi password in"
warn "plain text. Delete or secure it after the Pi has connected successfully."
echo