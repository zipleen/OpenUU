#!/usr/bin/env bash
# Network check of the window host (docs/research/openuu-plan.md, step 2): records every socket of the running app for
# some seconds, while you connect from a device and share a window. It fails if the app uses anything other than:
#   - UDP on its port (the QUIC listener), with peers on the local network only;
#   - mDNS: UDP port 5353, multicast 224.0.0.251 or ff02::fb;
#   - UDP on the loopback address (mdns-sd wakes its own thread that way);
#   - a UDP socket "connected" to <local address>:9 (the core asks the system for the route to a peer; it sends nothing).
# Every TCP socket fails the check, also a connection to a proxy program on this Mac.
#
#   bismon/window-host/check-network.sh [seconds]          lsof every 0.2 s (default 120 s). No sudo.
#   sudo bismon/window-host/check-network.sh [seconds]     also records every packet of the app (tcpdump on pktap).
#
# lsof can miss a socket that lives less than 0.2 s; the packet capture does not. Run it as root for the real check.
# The same addresses as patch 0004: private IPv4 on any subnet, 100.64.0.0/10 (a tailnet), link-local, IPv6 ULA.
set -uo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
SECONDS_TO_RUN="${1:-120}"
EXECUTABLE="BismonWindowHost"
BUNDLE_ID="$(sed -n 's/^ *static let bundleID = "\(.*\)"$/\1/p' "$ROOT/Sources/BismonWindowHost/AppIdentity.swift" | head -1)"
# Under sudo, read the setting of the user, not of root.
if [[ -n "${SUDO_USER:-}" ]]; then
    PORT="$(sudo -u "$SUDO_USER" defaults read "$BUNDLE_ID" port 2>/dev/null || echo 39481)"
else
    PORT="$(defaults read "$BUNDLE_ID" port 2>/dev/null || echo 39481)"
fi

PID="$(pgrep -x "$EXECUTABLE" | head -1)"
[[ -n "$PID" ]] || { echo "error: $EXECUTABLE does not run. Open the app first." >&2; exit 2; }
echo "Recording $EXECUTABLE (pid $PID, port $PORT) for $SECONDS_TO_RUN s. Connect a device and share a window now."

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"; [[ -n "${DUMP_PID:-}" ]] && kill "$DUMP_PID" 2>/dev/null' EXIT

if [[ $EUID -eq 0 ]]; then
    # pktap gives the process of each packet; -Q keeps only ours.
    tcpdump -i pktap,all -Q "pid=$PID" -n -t -q -l > "$WORK/packets" 2>"$WORK/tcpdump.err" &
    DUMP_PID=$!
fi

end=$((SECONDS + SECONDS_TO_RUN))
while (( SECONDS < end )); do
    kill -0 "$PID" 2>/dev/null || { echo "The app stopped."; break; }
    # Fields: P = protocol, n = name ("local" or "local->remote").
    lsof -nP -a -p "$PID" -i -F Pn 2>/dev/null | awk '/^P/ { p = substr($0, 2) } /^n/ { print p, substr($0, 2) }' >> "$WORK/sockets"
    sleep 0.2
done
[[ -n "${DUMP_PID:-}" ]] && { kill "$DUMP_PID" 2>/dev/null; wait "$DUMP_PID" 2>/dev/null; }

# Private (RFC 1918), 100.64.0.0/10 (a tailnet), link-local, unique local IPv6 (also a tailnet's fd7a:115c:a1e0::/48)
# and loopback, as patch 0004.
# "[fe80::1%en0]" -> "fe80::1"; "::ffff:10.0.0.2" -> "10.0.0.2".
plain() { local a="${1#[}"; a="${a%]}"; a="${a%%\%*}"; printf '%s' "${a#::ffff:}"; }
is_local() {
    local a; a="$(plain "$1")"
    case "$a" in
        10.*|192.168.*|169.254.*|127.*|::1|fe80:*|fe80::*) return 0 ;;
        172.1[6-9].*|172.2[0-9].*|172.3[01].*) return 0 ;;
        100.6[4-9].*|100.[7-9][0-9].*|100.1[01][0-9].*|100.12[0-7].*) return 0 ;;
        fc*|fd*) return 0 ;;
    esac
    return 1
}
is_loopback() { local a; a="$(plain "$1")"; [[ "$a" == 127.* || "$a" == "::1" ]]; }
is_mdns_group() { local a; a="$(plain "$1")"; [[ "$a" == "224.0.0.251" || "$a" == ff02::fb* ]]; }
split() { REPLY_ADDR="${1%:*}"; REPLY_PORT="${1##*:}"; }   # "addr:port" or "[v6]:port"

bad=0
check_socket() {
    local proto="$1" name="$2" verdict="BAD"
    if [[ "$proto" == "UDP" ]]; then
        if [[ "$name" != *"->"* ]]; then
            split "$name"
            if [[ "$REPLY_PORT" == "$PORT" || "$REPLY_PORT" == "5353" ]] || is_loopback "$REPLY_ADDR"; then verdict="ok"; fi
        else
            split "${name%%->*}"; local lport="$REPLY_PORT" laddr="$REPLY_ADDR"
            split "${name##*->}"; local rport="$REPLY_PORT" raddr="$REPLY_ADDR"
            if is_loopback "$laddr" && is_loopback "$raddr"; then verdict="ok"
            elif [[ "$rport" == "9" ]] && is_local "$raddr"; then verdict="ok"         # route question, sends nothing
            elif [[ "$lport" == "$PORT" ]] && is_local "$raddr"; then verdict="ok"
            elif [[ "$rport" == "5353" ]] && is_mdns_group "$raddr"; then verdict="ok"
            fi
        fi
    fi
    [[ "$verdict" == "BAD" ]] && bad=1
    printf '  %-3s %-4s %s\n' "$verdict" "$proto" "$name"
}

echo "Sockets:"
if [[ -s "$WORK/sockets" ]]; then
    while read -r proto name; do check_socket "$proto" "$name"; done < <(sort -u "$WORK/sockets")
else
    echo "  none seen (is the app on?)"
fi

if [[ -n "${DUMP_PID:-}" ]]; then
    echo "Packets (source > destination, counted):"
    # tcpdump -q -t: "IP 192.168.1.5.39481 > 192.168.1.20.50000: UDP, length 1200" (IPv6: "IP6 fe80::1.5353 > ...").
    awk '$1 == "IP" || $1 == "IP6" { sub(/:$/, "", $4); print $1, $2, $4, $5 }' "$WORK/packets" \
        | sed 's/,$//' | sort | uniq -c > "$WORK/flows"
    while read -r count family src dst proto; do
        sport="${src##*.}"; saddr="${src%.*}"; dport="${dst##*.}"; daddr="${dst%.*}"
        verdict="BAD"
        if [[ "$proto" == "UDP" ]]; then
            if is_loopback "$saddr" && is_loopback "$daddr"; then verdict="ok"
            elif [[ "$sport" == "5353" || "$dport" == "5353" ]] && { is_mdns_group "$daddr" || is_local "$daddr"; }; then verdict="ok"
            elif [[ "$sport" == "$PORT" ]] && is_local "$daddr"; then verdict="ok"
            elif [[ "$dport" == "$PORT" ]] && is_local "$saddr"; then verdict="ok"
            fi
        fi
        [[ "$verdict" == "BAD" ]] && bad=1
        printf '  %-3s %6s %s %s > %s %s\n' "$verdict" "$count" "$family" "$src" "$dst" "$proto"
    done < "$WORK/flows"
    [[ -s "$WORK/flows" ]] || { echo "  none"; [[ -s "$WORK/tcpdump.err" ]] && sed 's/^/  tcpdump: /' "$WORK/tcpdump.err"; }
else
    echo "Packets: not recorded (run with sudo for that)."
fi

if (( bad )); then
    echo "FAILED: the app used the network outside the local rules above."
    exit 1
fi
echo "Passed: only the local port, mDNS and loopback."
