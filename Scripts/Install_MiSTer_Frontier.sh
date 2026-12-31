#!/bin/bash
# Re-exec under bash if started with `sh <script>`: this file uses bash
# features (arrays, `read -d`) that ash mishandles instead of refusing.
[ -n "$BASH_VERSION" ] || exec bash "$0" "$@"
#
# MiSTer Frontier - One-time install
#
# Run this from MiSTer's Scripts menu after the first 'update_all' that
# pulls in MiSTer Frontier files. It does what update_all cannot:
#
#   1. Removes our retired installers, which break a working core
#   2. Checks that every core's files are present and not empty
#   3. Sets the executable bits
#   4. Moves games from the old per-build OpenBOR folders
#   5. Registers Master_Daemon in user-startup.sh and starts it
#
# It never deletes games. Safe to run more than once.
#
# A NEW CORE MUST BE ADDED to the check_build calls in step 2.

FAT="/media/fat"
MASTER="$FAT/MiSTer_Frontier/Master_Daemon.sh"
STARTUP="$FAT/linux/user-startup.sh"
STARTUP_UNDERSCORE="$FAT/linux/_user-startup.sh"

echo "=== MiSTer Frontier -- One-time setup ==="
echo

if [ ! -s "$MASTER" ]; then
    echo "ERROR: $MASTER is missing or empty."
    echo
    echo "Turn on MiSTer Frontier in update_all, run update_all, then run"
    echo "this script again. Nothing was changed."
    exit 1
fi

# --- 1) Retired per-core installers ----------------------------------------
# They download from folders that no longer exist, and wget empties the
# existing core before it finds that out. Checked by content: somebody else's
# script could have the same name.
for f in "$FAT/Scripts/Install_PICO-8.sh" "$FAT/Scripts/Install_OpenBOR.sh"; do
    if [ -f "$f" ] && grep -qE 'REPO(_URL)?=.*MiSTerOrganize/MiSTer_' "$f"; then
        rm -f "$f" && echo "  OK Removed outdated installer $f"
    fi
done

# What they leave behind: an emptied core in PICO-8's original _Console home.
# Only 0-byte files are removed; a working old core there is left alone.
for f in "$FAT/_Console/PICO-8.rbf" \
         "$FAT/_Console/PICO-8"_[0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9].rbf; do
    if [ -f "$f" ] && [ ! -s "$f" ]; then
        rm -f "$f" && echo "  OK Removed empty core file $f"
    fi
done

# --- 2) Are the core files really there? -----------------------------------
GOOD=0
BAD=0

# $1 = build name, $2 = games folder, $3... = extra files that must be there
check_build() {
    local build="$1" dir="$2" rbf="" f p root problems=""
    shift 2
    for f in "$FAT/_Other/${build}"_[0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9].rbf; do
        [ -f "$f" ] || continue
        if [ -s "$f" ]; then rbf="$f"; else problems="$problems
      EMPTY   $f"; fi
    done
    p="$FAT/games/$dir/$build"
    # Neither half present: this core was not chosen in update_all.
    [ -z "$rbf$problems" ] && [ ! -e "$p" ] && return 0
    [ -z "$rbf$problems" ] && problems="$problems
      MISSING $FAT/_Other/${build}_<date>.rbf"

    for p in "$p" "$FAT/games/$dir/_handler.sh" "$@"; do
        [ -s "$p" ] && continue
        if [ -e "$p" ]; then
            problems="$problems
      EMPTY   $p"
            continue
        fi
        problems="$problems
      MISSING $p"
        for root in /media/usb0 /media/usb1 /media/usb2 /media/usb3 /media/usb4 /media/usb5 "$FAT/cifs"; do
            [ -s "$root${p#"$FAT"}" ] && problems="$problems
              (found on $root, but this core only runs from $FAT/games)"
        done
    done

    if [ -z "$problems" ]; then
        GOOD=$((GOOD + 1))
        echo "  OK $build files are complete"
    else
        BAD=$((BAD + 1))
        echo "  ! $build is NOT complete:$problems"
    fi
}

check_build "PICO-8"       "PICO-8"  "$FAT/games/PICO-8/bios.p8"
check_build "OpenBOR_4086" "OpenBOR"
check_build "OpenBOR_7533" "OpenBOR"

how_to_fix() {
    echo "To fix it: delete any file marked EMPTY, check that the SD card has"
    echo "free space, run update_all, then run this script again."
}

if [ "$GOOD" -eq 0 ]; then
    echo
    echo "=== Setup NOT done ==="
    [ "$BAD" -eq 0 ] && echo "No MiSTer Frontier cores were found on this SD card."
    how_to_fix
    echo "Your existing cores and games were not changed."
    exit 1
fi

# --- 3) Executable bits ----------------------------------------------------
# update_all's downloads arrive without them. FAT/exFAT ignores the bit, but
# games/ on an NFS share does not, and the cores then show a black screen.
for f in "$MASTER" \
         "$FAT/games/PICO-8/PICO-8" "$FAT/games/PICO-8/_handler.sh" \
         "$FAT/games/OpenBOR/OpenBOR_4086" "$FAT/games/OpenBOR/OpenBOR_7533" \
         "$FAT/games/OpenBOR/_handler.sh"; do
    [ -f "$f" ] && chmod 0755 "$f" 2>/dev/null
done
echo "  OK Set executable permissions"

# --- 4) Old per-build OpenBOR folders --------------------------------------
# Both builds now share games/OpenBOR/. Moves, never deletes: anything whose
# name already exists in the new folder stays where it is and is reported.
NEWPAKS="$FAT/games/OpenBOR/Paks"
for old in "$FAT/games/OpenBOR_4086" "$FAT/games/OpenBOR_7533"; do
    [ -d "$old" ] || continue
    moved=0
    mkdir -p "$NEWPAKS"
    # Packs sitting loose in the core folder, then everything inside Paks/.
    while IFS= read -r -d '' f; do
        [ -e "$NEWPAKS/$(basename "$f")" ] && continue
        mv "$f" "$NEWPAKS/" 2>/dev/null && moved=$((moved + 1))
    done < <(find "$old" -maxdepth 1 -type f -iname '*.pak' -print0
             [ -d "$old/Paks" ] && find "$old/Paks" -mindepth 1 -maxdepth 1 -print0)
    # Files we shipped there, by exact name.
    b="${old##*_}"
    rm -f "$old/OpenBOR" "$old/_handler.sh" "$old/openbor_${b}_daemon.sh" 2>/dev/null
    rm -rf "$old/Logs" "$old/.Logs" 2>/dev/null
    rmdir "$old/Paks" 2>/dev/null
    rmdir "$old" 2>/dev/null
    if [ "$moved" -gt 0 ]; then
        echo "  OK MOVED $moved item(s) from $old"
        echo "     Your packs are now in $NEWPAKS"
    fi
    [ -d "$old" ] && echo "  ! Some files are still in $old (kept; not deleted)"
done

rm -rf "$FAT/games/OpenBOR/Logs" "$FAT/logs/OpenBOR" 2>/dev/null
for b in 4086 7533; do
    rm -f "$FAT/docs/OpenBOR_$b/README.md" 2>/dev/null
    rmdir "$FAT/docs/OpenBOR_$b" 2>/dev/null
done

# --- 5) Boot entry ---------------------------------------------------------
# MiSTer runs linux/user-startup.sh. linux/_user-startup.sh is a disabled
# template, so a user who only has that one needs it copied to the live name.
if [ ! -f "$STARTUP" ]; then
    if [ -f "$STARTUP_UNDERSCORE" ]; then
        cp -f "$STARTUP_UNDERSCORE" "$STARTUP"
        echo "  OK Created $STARTUP from $STARTUP_UNDERSCORE"
    else
        printf '#!/bin/sh\n' > "$STARTUP"
        echo "  OK Created $STARTUP"
    fi
    chmod +x "$STARTUP"
fi

sed -i -e '/pico8_daemon\.sh/d' \
       -e '/openbor_4086_daemon\.sh/d' \
       -e '/openbor_7533_daemon\.sh/d' \
       -e '/PICO-8 auto-launch daemon/d' \
       -e '/OpenBOR.*auto-launch daemon/d' "$STARTUP"

if ! grep -qF "Master_Daemon.sh" "$STARTUP"; then
    # Comment byte-identical to Master_Daemon.sh's own; Uninstall matches it.
    printf '\n# MiSTer Frontier -- hybrid core master daemon\nbash %s &\n' "$MASTER" >> "$STARTUP"
fi
if grep -qF "Master_Daemon.sh" "$STARTUP"; then
    echo "  OK Starts at boot ($STARTUP)"
else
    BAD=$((BAD + 1))
    echo "  ! Could not write $STARTUP -- the cores will not start after a reboot"
fi

# --- 6) Start Master_Daemon now --------------------------------------------
# It is a SINGLETON: two of them fight over the same video buffer and cause
# jitter on every game. TERM, then KILL, and never start one beside a survivor.
# Count daemons, not the short-lived subshells a daemon forks (same command
# line, but their parent is itself a daemon). Do NOT test for parent == 1: while
# this script is still running, IT is the new daemon's parent, so that test
# reported "failed to start" after every successful start.
count_daemons() {
    ps -e -o pid,ppid,args 2>/dev/null \
    | awk '/bash.*Master_Daemon\.sh/ && !/awk/ { par[$1] = $2 }
           END { for (p in par) if (!(par[p] in par)) n++; print n + 0 }'
}

for s in pico8_daemon.sh openbor_4086_daemon.sh openbor_7533_daemon.sh Master_Daemon.sh; do
    pkill -TERM -f "$s" 2>/dev/null
done
sleep 2
for s in pico8_daemon.sh openbor_4086_daemon.sh openbor_7533_daemon.sh Master_Daemon.sh; do
    pkill -KILL -f "$s" 2>/dev/null
done
sleep 1

if [ "$(count_daemons)" -ne 0 ]; then
    BAD=$((BAD + 1))
    echo "  ! The old background helper would not stop. Reboot, then run this again."
else
    nohup bash "$MASTER" </dev/null >/dev/null 2>&1 &
    sleep 1
    n=$(count_daemons)
    if [ "$n" -eq 1 ]; then
        echo "  OK Background helper started"
    else
        BAD=$((BAD + 1))
        echo "  ! Expected 1 background helper, found $n. Reboot, then run this again."
    fi
fi

echo
if [ "$BAD" -gt 0 ]; then
    echo "=== Setup finished WITH PROBLEMS ==="
    echo "See the lines marked ! above. Everything marked OK will work."
    how_to_fix
    exit 1
fi
echo "=== Setup complete ==="
echo "Load a MiSTer Frontier core from the _Other menu. No reboot needed."
echo "You only need this script once; update_all keeps everything current."
echo
