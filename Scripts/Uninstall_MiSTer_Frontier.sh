#!/bin/bash
# Re-exec under bash if started with `sh <script>`: this file uses bash
# features (arrays, `read -n 1`) that ash mishandles instead of refusing.
[ -n "$BASH_VERSION" ] || exec bash "$0" "$@"
#
# MiSTer Frontier - Uninstall
#
# Run from the Scripts menu, or:
#   bash /media/fat/Scripts/Uninstall_MiSTer_Frontier.sh
#
# RULE: this script only ever deletes files MiSTer Frontier ships, by EXACT
# NAME. No "every file in the folder", no "<CoreName>_*", and no treating any
# folder with a _handler.sh as ours. Earlier versions did each of those, and
# each one could delete something that belonged to the user.
#
# A NEW CORE MUST BE ADDED to CORES, builds_of and files_of below. That is
# deliberate: a core missing from the list is left behind and reported, which
# is a far smaller problem than deleting a file we do not own.
#
# Safe mode  : removes the cores. Never touches games, saves or settings.
# Purge mode : also removes our cores' games, saves and settings, after listing
#              every folder with its file count. SD card only: games on USB or
#              a network share are listed, never deleted.

set -u   # no `set -e`: most targets are optional

FAT="/media/fat"
STARTUP="$FAT/linux/user-startup.sh"
STARTUP_UNDERSCORE="$FAT/linux/_user-startup.sh"

# Where update_all may have placed games/ and docs/ (its storage_priority).
ROOTS=("$FAT")
for d in /media/usb0 /media/usb1 /media/usb2 /media/usb3 /media/usb4 /media/usb5 "$FAT/cifs"; do
    [ -d "$d" ] && ROOTS+=("$d")
done

CORES=("PICO-8" "OpenBOR")

builds_of() {   # RBF / saves / logs names for a core
    case "$1" in
        PICO-8)  echo "PICO-8" ;;
        OpenBOR) echo "OpenBOR_4086 OpenBOR_7533" ;;
    esac
}

files_of() {    # every file we ship or once shipped, relative to a root
    case "$1" in
        PICO-8)
            echo "games/PICO-8/PICO-8"
            echo "games/PICO-8/bios.p8"
            echo "games/PICO-8/_handler.sh"
            echo "docs/PICO-8/README.md"
            # retired names
            echo "games/PICO-8/boot.rom"
            echo "games/PICO-8/pico8_daemon.sh"
            ;;
        OpenBOR)
            echo "games/OpenBOR/OpenBOR_4086"
            echo "games/OpenBOR/OpenBOR_7533"
            echo "games/OpenBOR/_handler.sh"
            echo "docs/OpenBOR/README.md"
            # retired per-build layout. games/OpenBOR/OpenBOR is NOT listed:
            # an unrelated OpenBOR port uses that name.
            for b in 4086 7533; do
                echo "games/OpenBOR_$b/OpenBOR"
                echo "games/OpenBOR_$b/_handler.sh"
                echo "games/OpenBOR_$b/openbor_${b}_daemon.sh"
                echo "docs/OpenBOR_$b/README.md"
            done
            ;;
    esac
}

game_dirs_of() {
    case "$1" in
        PICO-8)  echo "PICO-8" ;;
        OpenBOR) echo "OpenBOR OpenBOR_4086 OpenBOR_7533" ;;
    esac
}

# Every installed file of ours, one per line.
list_ours() {
    local core root rel b f
    for core in "${CORES[@]}"; do
        for root in "${ROOTS[@]}"; do
            files_of "$core" | while read -r rel; do
                [ -f "$root/$rel" ] && echo "$root/$rel"
            done
        done
        for b in $(builds_of "$core"); do
            # _Console and the undated name are where PICO-8 first shipped.
            for f in "$FAT/_Other/${b}"_[0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9].rbf \
                     "$FAT/_Console/${b}"_[0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9].rbf \
                     "$FAT/_Console/${b}.rbf"; do
                [ -f "$f" ] && echo "$f"
            done
        done
    done
    for f in "$FAT/MiSTer_Frontier/Master_Daemon.sh" "$FAT/Scripts/Install_MiSTer_Frontier.sh"; do
        [ -f "$f" ] && echo "$f"
    done
    # Retired per-core installers. They overwrite a working core with an empty
    # file, because their download links no longer exist. Checked by content:
    # somebody else's script could have the same name.
    for f in "$FAT/Scripts/Install_PICO-8.sh" "$FAT/Scripts/Install_OpenBOR.sh"; do
        [ -f "$f" ] && grep -qE 'REPO(_URL)?=.*MiSTerOrganize/MiSTer_' "$f" && echo "$f"
    done
    return 0
}

count_files() { find "$1" -type f 2>/dev/null | wc -l | tr -d ' '; }
count_games() {
    find "$1" -type f \( -iname '*.pak' -o -iname '*.p8' -o -iname '*.p8.png' \) \
        ! -name 'bios.p8' 2>/dev/null | wc -l | tr -d ' '
}

# User content on the SD card that Purge would delete.
list_purge() {
    local core b d f
    for core in "${CORES[@]}"; do
        for d in $(game_dirs_of "$core"); do
            [ -d "$FAT/games/$d" ] && echo "$FAT/games/$d"
        done
        for b in $(builds_of "$core"); do
            for d in saves savestates replays logs; do
                [ -d "$FAT/$d/$b" ] && echo "$FAT/$d/$b"
            done
            [ -f "$FAT/config/$b.cfg" ] && echo "$FAT/config/$b.cfg"
        done
    done
    # Our cores' own settings files (PICO-8, then OpenBOR's fallback).
    for f in "$FAT/config/zepto8.cfg" "$FAT/config/default.cfg"; do
        [ -f "$f" ] && echo "$f"
    done
    return 0
}

echo "=== MiSTer Frontier -- Uninstall ==="
echo

OURS=$(list_ours)
if [ -z "$OURS" ]; then
    echo "No MiSTer Frontier files were found. Nothing was changed."
    exit 0
fi

echo "These MiSTer Frontier files will be removed:"
echo "$OURS" | sed 's/^/  /'
echo

# --- Mode -----------------------------------------------------------------
PURGE="no"
if [ -t 0 ]; then
    echo "  [S] Safe  -- removes only the files listed above."
    echo "      Your games, saves and settings are kept."
    echo "  [P] Purge -- also deletes your games, saves and settings"
    echo "      for these cores. You will see the full list first."
    echo "  [Q] Quit  -- changes nothing."
    echo
    choice=""
    read -n 1 -r -p "Choice [S/P/Q]: " choice
    echo
    echo
    case "$choice" in
        [Ss]) ;;
        [Pp])
            PURGE_LIST=$(list_purge)
            if [ -z "$PURGE_LIST" ]; then
                echo "There are no games, saves or settings to delete."
                echo "Continuing as Safe."
            else
                echo "PURGE WILL PERMANENTLY DELETE:"
                echo
                while IFS= read -r p; do
                    if [ -d "$p" ]; then
                        n=$(count_games "$p")
                        if [ "$n" -gt 0 ]; then
                            echo "  $p/  ($(count_files "$p") files, $n of them GAMES)"
                        else
                            echo "  $p/  ($(count_files "$p") files)"
                        fi
                    else
                        echo "  $p"
                    fi
                done <<< "$PURGE_LIST"
                echo
                echo "This includes any games you copied there yourself."
                echo "They cannot be restored by reinstalling."
                echo
                confirm=""
                read -n 1 -r -p "Type Y to delete all of it, any other key to cancel: " confirm
                echo
                case "$confirm" in
                    [Yy]) PURGE="yes" ;;
                    *) echo "Cancelled. Nothing was changed."; exit 0 ;;
                esac
            fi
            ;;
        *) echo "Cancelled. Nothing was changed."; exit 0 ;;
    esac
else
    echo "(No keyboard input available -- using Safe mode)"
fi
echo

# --- 1) Stop our programs -------------------------------------------------
echo "1/4  Stopping MiSTer Frontier..."
stop_ours() {   # $1 = signal
    local s core b d pid cwd
    for s in Master_Daemon.sh pico8_daemon.sh openbor_4086_daemon.sh openbor_7533_daemon.sh; do
        pkill "-$1" -f "$s" 2>/dev/null
    done
    for core in "${CORES[@]}"; do
        for b in $(builds_of "$core"); do killall "-$1" "$b" 2>/dev/null; done
    done
    # Anything still running from one of our game folders, whatever its name.
    for pid in $(ls -1 /proc 2>/dev/null | grep -E '^[0-9]+$'); do
        cwd=$(readlink "/proc/$pid/cwd" 2>/dev/null) || continue
        for core in "${CORES[@]}"; do
            for d in $(game_dirs_of "$core"); do
                [ "$cwd" = "$FAT/games/$d" ] && [ "$pid" != "$$" ] && kill "-$1" "$pid" 2>/dev/null
            done
        done
    done
    return 0
}
cd / || exit 1
stop_ours TERM
sleep 2
stop_ours KILL
sleep 1

# --- 2) Boot entry --------------------------------------------------------
echo "2/4  Removing the boot entry..."
for f in "$STARTUP" "$STARTUP_UNDERSCORE"; do
    [ -f "$f" ] || continue
    sed -i -e '/# MiSTer Frontier .* hybrid core master daemon/d' \
           -e '/MiSTer_Frontier\/Master_Daemon\.sh/d' \
           -e '/pico8_daemon\.sh/d' \
           -e '/openbor_4086_daemon\.sh/d' \
           -e '/openbor_7533_daemon\.sh/d' \
           -e '/PICO-8 auto-launch daemon/d' \
           -e '/OpenBOR.*auto-launch daemon/d' "$f"
done

# --- 3) Our files ---------------------------------------------------------
echo "3/4  Removing MiSTer Frontier files..."
while IFS= read -r f; do rm -f "$f" 2>/dev/null; done <<< "$OURS"
rm -f /tmp/pico8_* /tmp/openbor_* 2>/dev/null
# "Last picked game" pointers, so a later install does not auto-load one.
for s in PICO-8 OpenBOR OpenBOR_4086 OpenBOR_7533; do rm -f "$FAT/config/$s.s0" 2>/dev/null; done
# rmdir only removes EMPTY folders, so this can never take anything with it.
tidy() {
    local root core d
    for root in "${ROOTS[@]}"; do
        for core in "${CORES[@]}"; do
            for d in $(game_dirs_of "$core"); do
                rmdir "$root/games/$d/Paks" "$root/games/$d/Carts" 2>/dev/null
                rmdir "$root/games/$d" "$root/docs/$d" 2>/dev/null
            done
        done
    done
    rmdir "$FAT/MiSTer_Frontier" 2>/dev/null
    return 0
}
tidy

# --- 4) User content ------------------------------------------------------
if [ "$PURGE" = "yes" ]; then
    echo "4/4  Deleting games, saves and settings (Purge)..."
    # Exactly the list that was shown and confirmed.
    while IFS= read -r p; do rm -rf "$p" 2>/dev/null; done <<< "$PURGE_LIST"
else
    echo "4/4  Keeping your games, saves and settings (Safe)"
fi

# --- Report what is actually on disk now -----------------------------------
echo
KEPT=""
for root in "${ROOTS[@]}"; do
    for core in "${CORES[@]}"; do
        for d in $(game_dirs_of "$core"); do
            [ -d "$root/games/$d" ] || continue
            KEPT="$KEPT  $root/games/$d/  ($(count_games "$root/games/$d") games)
"
        done
    done
done
if [ -n "$KEPT" ]; then
    echo "Your games are still here:"
    printf '%s' "$KEPT"
    echo
fi

for h in "$FAT"/games/*/_handler.sh; do
    [ -f "$h" ] || continue
    echo "Not touched (not a MiSTer Frontier core): $(dirname "$h")"
done

LEFT=$(list_ours)
if [ -n "$LEFT" ]; then
    echo
    echo "=== Uninstall NOT complete ==="
    echo "These files could not be removed:"
    echo "$LEFT" | sed 's/^/  /'
    exit 1
fi
rm -f "$FAT/Scripts/Uninstall_MiSTer_Frontier.sh" 2>/dev/null

echo
echo "=== Uninstall complete ==="
echo
echo "One step left: turn MiSTer Frontier off in update_all's settings, or"
echo "the next update will download it again. If you added it by hand, remove"
echo "its section from /media/fat/downloader.ini instead (the section whose"
echo "db_url contains MiSTerOrganize/MiSTer_Frontier)."
echo
