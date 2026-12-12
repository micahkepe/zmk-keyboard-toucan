# Run inside the nix dev shell (`direnv allow` once, or `nix develop`).

set default-list

build_dir := "build"
board := "seeeduino_xiao_ble"

# Fetch/refresh ZMK, Zephyr and modules pinned in config/west.yml
init:
    [ -d .west ] || west init -l config
    west update --fetch-opt=--filter=tree:0
    west zephyr-export

# Build the left (central) half: display + ZMK Studio over USB
left:
    west build -p auto -s zmk/app -d {{ build_dir }}/left -b {{ board }} -S studio-rpc-usb-uart -- \
        -DZMK_CONFIG="{{ justfile_directory() }}/config" \
        -DZMK_EXTRA_MODULES="{{ justfile_directory() }}" \
        -DSHIELD="toucan_left rgbled_adapter nice_view_gem" \
        -DCONFIG_ZMK_STUDIO=y
    cp {{ build_dir }}/left/zephyr/zmk.uf2 {{ build_dir }}/toucan_left.uf2

# Build the right (peripheral) half: trackpad
right:
    west build -p auto -s zmk/app -d {{ build_dir }}/right -b {{ board }} -- \
        -DZMK_CONFIG="{{ justfile_directory() }}/config" \
        -DZMK_EXTRA_MODULES="{{ justfile_directory() }}" \
        -DSHIELD="toucan_right rgbled_adapter"
    cp {{ build_dir }}/right/zephyr/zmk.uf2 {{ build_dir }}/toucan_right.uf2

# Build the settings reset firmware
reset:
    west build -p auto -s zmk/app -d {{ build_dir }}/reset -b {{ board }} -- -DSHIELD=settings_reset
    cp {{ build_dir }}/reset/zephyr/zmk.uf2 {{ build_dir }}/settings_reset.uf2

# Build both halves
build: left right

# Copy a built half to a XIAO in bootloader mode (double-tap reset)
[arg("side", pattern="left|right", help="which half to flash")]
flash side:
    #!/usr/bin/env bash
    set -euo pipefail
    echo "Waiting for XIAO bootloader drive (double-tap reset)..."
    until vol=$(ls -d /Volumes/XIAO* 2>/dev/null | head -1) && [ -n "$vol" ]; do sleep 0.5; done
    cp "{{ build_dir }}/toucan_{{ side }}.uf2" "$vol/" || true  # drive ejects mid-copy; that's normal
    echo "Flashed {{ side }} via $vol"

# Tidy up.
clean:
    rm -rf {{ build_dir }}
