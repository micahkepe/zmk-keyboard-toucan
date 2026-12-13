# Run inside the nix dev shell (`direnv allow` once, or `nix develop`).

set default-list

build_dir := "build"
board := "seeeduino_xiao_ble"

# Format C files.
[group("dev")]
fmt:
    clang-format -i $(fd --extension c --hidden)

# Fetch/refresh ZMK, Zephyr and modules pinned in config/west.yml
[group("dev")]
init:
    [ -d .west ] || west init -l config
    west update --fetch-opt=--filter=tree:0
    west zephyr-export

# Build the left (central) half: display + ZMK Studio over USB
[group("flashing")]
left:
    west build -p auto -s zmk/app -d {{ build_dir }}/left -b {{ board }} -S studio-rpc-usb-uart -- \
        -DZMK_CONFIG="{{ justfile_directory() }}/config" \
        -DBOARD_ROOT="{{ justfile_directory() }}" \
        -DSHIELD="toucan_left rgbled_adapter nice_view_gem" \
        -DCONFIG_ZMK_STUDIO=y
    cp {{ build_dir }}/left/zephyr/zmk.uf2 {{ build_dir }}/toucan_left.uf2

# Build the right (peripheral) half: trackpad
[group("flashing")]
right:
    west build -p auto -s zmk/app -d {{ build_dir }}/right -b {{ board }} -- \
        -DZMK_CONFIG="{{ justfile_directory() }}/config" \
        -DBOARD_ROOT="{{ justfile_directory() }}" \
        -DSHIELD="toucan_right rgbled_adapter"
    cp {{ build_dir }}/right/zephyr/zmk.uf2 {{ build_dir }}/toucan_right.uf2

# Right half with USB logging + trackpad driver debug logs.
#
# Flash with `just flash right-debug`.
[group("debug")]
right-debug:
    west build -p auto -s zmk/app -d {{ build_dir }}/right-debug -b {{ board }} -S zmk-usb-logging -- \
        -DZMK_CONFIG="{{ justfile_directory() }}/config" \
        -DBOARD_ROOT="{{ justfile_directory() }}" \
        -DSHIELD="toucan_right rgbled_adapter" \
        -DCONFIG_INPUT_LOG_LEVEL_DBG=y \
        -DCONFIG_LOG_PROCESS_THREAD_STARTUP_DELAY_MS=8000
    cp {{ build_dir }}/right-debug/zephyr/zmk.uf2 {{ build_dir }}/toucan_right-debug.uf2

# Tail USB logs from a half running a logging build (Ctrl-t q to quit)
[group("debug")]
log:
    mkdir -p {{ build_dir }}/logs
    # `latest` = most recently attached port; tio reconnects across board resets.
    # Exclude macOS built-in ports, or tio grabs them while the board re-enumerates.
    tio --auto-connect latest --exclude-devices '*Bluetooth*,*debug-console*' \
        --timestamp --log --log-directory {{ build_dir }}/logs

# Build the settings reset firmware
[group("flashing")]
reset:
    west build -p auto -s zmk/app -d {{ build_dir }}/reset -b {{ board }} -- -DSHIELD=settings_reset
    cp {{ build_dir }}/reset/zephyr/zmk.uf2 {{ build_dir }}/settings_reset.uf2

# Build both halves
[group("dev")]
build: left right compdb

# Merge left + right compile databases into build/compile_commands.json for clangd
[group("dev")]
compdb:
    #!/usr/bin/env python3
    import json, pathlib
    out, seen = [], set()
    for half in ("left", "right"):  # left first: it wins for shared files
        db = pathlib.Path("{{ build_dir }}") / half / "compile_commands.json"
        if not db.exists():
            continue
        for entry in json.loads(db.read_text()):
            if entry["file"] not in seen:
                seen.add(entry["file"])
                out.append(entry)
    pathlib.Path("{{ build_dir }}/compile_commands.json").write_text(json.dumps(out, indent=1))
    print(f"wrote {{ build_dir }}/compile_commands.json ({len(out)} files)")

# Copy a built half to a XIAO in bootloader mode (double-tap reset)
[arg("side", pattern="left|right|right-debug", help="which half to flash")]
[group("flashing")]
flash side:
    #!/usr/bin/env bash
    set -euo pipefail
    uf2="{{ build_dir }}/toucan_{{ side }}.uf2"
    [ -f "$uf2" ] || { echo "error: $uf2 not built (run: just {{ side }})" >&2; exit 1; }
    echo "Waiting for XIAO bootloader drive (double-tap reset)..."
    # The /Volumes/XIAO* dir appears (root-owned, empty) before the FAT volume
    # is mounted on it, so wait for a file the bootloader serves.
    until vol=$(dirname "$(ls /Volumes/XIAO*/INFO_UF2.TXT 2>/dev/null | head -1)") \
        && [ "$vol" != "." ]; do sleep 0.5; done
    echo "Copying $uf2 -> $vol"
    # The bootloader reboots as soon as it has the image, which can make cp
    # report an error even on success. Judge by whether the drive goes away.
    /bin/cp -X "$uf2" "$vol/" || true
    for _ in $(seq 20); do
        [ -d "$vol" ] && [ -f "$vol/INFO_UF2.TXT" ] || { echo "Flashed {{ side }} (board rebooted)"; exit 0; }
        sleep 0.5
    done
    echo "error: $vol still mounted after copy; flash failed" >&2
    exit 1

# Tidy up.
[group("dev")]
clean:
    rm -rf {{ build_dir }}
