#!/bin/bash
# Run this with sudo only from a folder that nobody but you can write to: root runs what is in it.
# Run with sudo. Takes about 10 seconds, 60 at most. Needs the program `tunping` beside it.
# Creates two temporary utun devices, pings through the first, and stops. Only the first gets an
# address, and both disappear with the program that made them. Nothing else is changed.
PATH=/usr/bin:/bin:/usr/sbin:/sbin
DIR=$(cd "$(dirname "$0")" && pwd); DEMO=$DIR/tunping; RESULT=$DIR/macos-result.txt; LOG=$DIR/macos-demo.txt
HERE=192.0.2.1; THERE=192.0.2.2     # a range reserved for documentation
demo=; dev=; bad=0

[ "$(id -u)" = 0 ] || { echo "Run it with sudo."; exit 2; }
rm -f "$RESULT" "$LOG"; : > "$RESULT"; : > "$LOG"; chmod 644 "$RESULT" "$LOG"

say()   { echo "$*" | tee -a "$RESULT"; }
step()  { if [ "$1" = 0 ]; then say "PASS  $2"; else say "FAIL  $2"; bad=1; fi; }
limit() { perl -e 'alarm shift; exec @ARGV' "$@"; }      # limit SECONDS COMMAND...
in_use() { netstat -rn -f inet | grep -q '^192\.0\.2' || ifconfig | grep -q 'inet 192\.0\.2\.'; }

finish() {
    trap - EXIT; trap '' INT TERM HUP
    if [ -n "$demo" ]; then kill "$demo" 2>/dev/null; wait "$demo" 2>/dev/null; sleep 1; fi
    if [ -n "$dev" ]; then
        ! ifconfig "$dev" >/dev/null 2>&1 && ! in_use; step $? "nothing left behind: $dev and its route are gone"
    fi
    say "--- the demo said:"; cat "$LOG" | tee -a "$RESULT"
    [ $bad = 0 ] && say "ALL PASSED" || say "SOMETHING FAILED"
    echo "Saved in $RESULT"
    exit $bad
}
trap finish EXIT
trap 'say "INTERRUPTED"; bad=1; exit' INT TERM HUP

if in_use; then say "FAIL  192.0.2.0/24 is already in use here, nothing was done"; bad=1; exit; fi
before=" $(ifconfig -l) "

"$DEMO" "" 30 > "$LOG" 2>&1 & demo=$!                      # stops by itself after 30 seconds
for _ in 1 2 3 4 5 6 7 8 9 10; do grep -q '^opened \|^open ' "$LOG" && break; sleep 0.5; done
name=$(sed -n 's/^opened \(utun[0-9][0-9]*\)$/\1/p' "$LOG")
[ -n "$name" ] && [ "${before#* $name }" = "$before" ]; step $? "opens a new device and reads its name: ${name:-none}"
[ $bad = 0 ] || exit
dev=$name

mtu=$(ifconfig "$dev" | sed -n 's/.* mtu \([0-9]*\)$/\1/p')
sleep 1; grep -qx "mtu $mtu" "$LOG"; step $? "reads the MTU that ifconfig shows: $mtu"
grep -q '^woken by the socket' "$LOG"; step $? "waits, and a socket lent to the wait ends it"

out=$(ifconfig "$dev" inet $HERE $THERE up 2>&1); step $? "sets the address on $dev $out"
out=$(limit 10 ping -n -c 3 -t 6 $THERE 2>&1); echo "$out" | grep -q '3 packets received'
step $? "answers 3 pings: $(echo "$out" | grep 'packets received')"

out=$(limit 5 "$DEMO" "$dev" 1 2>&1); echo "$out" | grep -q 'NameInUse'
step $? "refuses a taken name: $(echo $out)"

n=100; while [ "${before#* utun$n }" != "$before" ]; do n=$((n + 1)); done
out=$(limit 8 "$DEMO" "utun$n" 1 2>&1); echo "$out" | grep -qx "opened utun$n"
step $? "opens the name it is given, utun$n: $(echo "$out" | head -1)"
