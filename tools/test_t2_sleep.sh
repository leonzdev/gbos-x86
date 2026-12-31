#!/bin/sh
# Host tests for Apple T2 Option A sleep guard (gbos_t2_sleep_config in usb/hook.sh):
# - No-op on non-T2 hardware (no PCI 106b:1801)
# - Holds gbos_t2_nosleep wake lock by default (unset / auto / screen_off) on Apple T2
# - Supports T2_SLEEP=s2idle, T2_SLEEP=s3/deep/off, and falls back safely on unknown values
# - Wired into usb/hook.sh ("on boot") and documented in usb/gbos.cfg
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT HUP INT TERM
fail() { echo "FAIL: $*" >&2; exit 1; }
ok() { echo "ok: $*"; }

sed -n '/^gbos_t2_sleep_config() {/,/^}/p' "$ROOT/usb/hook.sh" > "$T/fn.sh"
[ -s "$T/fn.sh" ] || fail "gbos_t2_sleep_config missing"
. "$T/fn.sh"

log() { echo "$*" >> "$T/log"; }
SYSFS=$T/sys

setup_sysfs() {
  rm -rf "$T/sys"
  mkdir -p "$T/sys/bus/pci/devices" "$T/sys/power"
  : > "$T/sys/power/wake_lock"
  printf 's2idle [deep]\n' > "$T/sys/power/mem_sleep"
}

add_pci() {
  mkdir -p "$T/sys/bus/pci/devices/$1"
  printf '%s\n' "$2" > "$T/sys/bus/pci/devices/$1/vendor"
  printf '%s\n' "$3" > "$T/sys/bus/pci/devices/$1/device"
}

run() { rm -f "$T/log"; : > "$T/log"; gbos_t2_sleep_config; }

# 1. Non-T2 PC: completely untouched regardless of T2_SLEEP.
setup_sysfs
add_pci 0000:00:02.0 0x8086 0x9a49
unset T2_SLEEP || true
run
[ -z "$GBOS_T2_SLEEP_BOOT" ] || fail "non-T2 set GBOS_T2_SLEEP_BOOT=$GBOS_T2_SLEEP_BOOT"
[ ! -s "$T/sys/power/wake_lock" ] || fail "non-T2 wrote wake_lock"
[ ! -s "$T/log" ] || fail "non-T2 logged: $(cat "$T/log")"
ok "non-T2 hardware: no-op"

# 2. Apple T2 (0x106b:0x1801) default (unset) -> holds gbos_t2_nosleep.
setup_sysfs
add_pci 0000:01:00.1 0x106b 0x1801
unset T2_SLEEP || true
run
[ "$GBOS_T2_SLEEP_BOOT" = "    write /sys/power/wake_lock gbos_t2_nosleep" ] || fail "default rc line: '$GBOS_T2_SLEEP_BOOT'"
grep -qx 'gbos_t2_nosleep' "$T/sys/power/wake_lock" || fail "default did not write wake_lock"
grep -q 'holding kernel wake lock gbos_t2_nosleep' "$T/log" || fail "default log: $(cat "$T/log")"
ok "Apple T2 default (unset): wake lock held + init write queued"

# 3. Uppercase hex 0x106B:0x1801 + explicit T2_SLEEP=screen_off.
setup_sysfs
add_pci 0000:01:00.1 0x106B 0x1801
T2_SLEEP=screen_off run
[ "$GBOS_T2_SLEEP_BOOT" = "    write /sys/power/wake_lock gbos_t2_nosleep" ] || fail "screen_off rc line"
grep -qx 'gbos_t2_nosleep' "$T/sys/power/wake_lock" || fail "screen_off did not write wake_lock"
ok "Apple T2 uppercase hex + T2_SLEEP=screen_off"

# 4. T2_SLEEP=s2idle -> writes s2idle to mem_sleep, no wake lock.
setup_sysfs
add_pci 0000:01:00.1 0x106b 0x1801
T2_SLEEP=s2idle run
[ "$GBOS_T2_SLEEP_BOOT" = "    write /sys/power/mem_sleep s2idle" ] || fail "s2idle rc line: '$GBOS_T2_SLEEP_BOOT'"
[ ! -s "$T/sys/power/wake_lock" ] || fail "s2idle wrote wake_lock"
grep -qx 's2idle' "$T/sys/power/mem_sleep" || fail "s2idle did not write mem_sleep"
ok "Apple T2 T2_SLEEP=s2idle"

# 5. T2_SLEEP=s3 / deep / off -> allows ACPI S3, no wake lock, no mem_sleep override.
for m in s3 deep off; do
  setup_sysfs
  add_pci 0000:01:00.1 0x106b 0x1801
  T2_SLEEP=$m run
  [ -z "$GBOS_T2_SLEEP_BOOT" ] || fail "$m set rc line: '$GBOS_T2_SLEEP_BOOT'"
  [ ! -s "$T/sys/power/wake_lock" ] || fail "$m wrote wake_lock"
  grep -q 'wake lock disabled' "$T/log" || fail "$m log: $(cat "$T/log")"
done
ok "Apple T2 T2_SLEEP=s3|deep|off: allows ACPI S3"

# 6. Unknown T2_SLEEP value -> falls back safely to screen_off.
setup_sysfs
add_pci 0000:01:00.1 0x106b 0x1801
T2_SLEEP=bogus run
[ "$GBOS_T2_SLEEP_BOOT" = "    write /sys/power/wake_lock gbos_t2_nosleep" ] || fail "bogus rc line"
grep -qx 'gbos_t2_nosleep' "$T/sys/power/wake_lock" || fail "bogus did not write wake_lock"
grep -q "T2_SLEEP='bogus' unknown, defaulting to screen_off" "$T/log" || fail "bogus log"
ok "Apple T2 unknown T2_SLEEP falls back safely to screen_off"

# 7. Unwritable/missing /sys/power/wake_lock at stage0 still queues init.rc write.
setup_sysfs
add_pci 0000:01:00.1 0x106b 0x1801
rm -f "$T/sys/power/wake_lock"
unset T2_SLEEP || true
run
[ "$GBOS_T2_SLEEP_BOOT" = "    write /sys/power/wake_lock gbos_t2_nosleep" ] || fail "missing wake_lock skipped rc line"
ok "missing wake_lock in stage0 still queues init.rc write"

# 8. No "$" in emitted init.rc line (init treats $ as property expansion).
case "$GBOS_T2_SLEEP_BOOT" in *'$'*) fail "init.rc line contains \$" ;; esac

# 9. hook.sh wiring & gbos.cfg documentation.
H=$ROOT/usb/hook.sh
grep -q '^  gbos_t2_sleep_config$' "$H" || fail "gbos_t2_sleep_config not called in hook.sh"
awk '/^on boot$/ { b=1; next } /^on / { b=0 } b && /^\$GBOS_T2_SLEEP_BOOT$/ { f=1 } END { exit !f }' "$H" \
  || fail "\$GBOS_T2_SLEEP_BOOT not wired under 'on boot'"
grep -q '^#T2_SLEEP=screen_off$' "$ROOT/usb/gbos.cfg" || fail "T2_SLEEP not documented in usb/gbos.cfg"
sh -n "$H" || fail "hook.sh syntax error"
sh -n "$ROOT/usb/gbos.cfg" || fail "gbos.cfg syntax error"
ok "hook.sh wiring, gbos.cfg documentation, and sh -n syntax"

echo "T2_SLEEP_TEST_PASS"
