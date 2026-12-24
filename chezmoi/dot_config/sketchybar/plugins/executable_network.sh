#!/bin/bash

# Sample physical Wi-Fi and Ethernet links once each, excluding VPN tunnels.
umask 077
export LC_ALL=C
cache="${TMPDIR:-$(getconf DARWIN_USER_TEMP_DIR)}/sketchybar-network-$(id -u)"
mkdir -p "${cache}" || exit 1
[[ -O ${cache} && ! -L ${cache} ]] || exit 1
state="${cache}/state"
[[ ! -L ${state} ]] || exit 1
rates=$(netstat -ibn 2>/dev/null | awk -v state="${state}" -v now="$(date +%s)" '
  function rate(bytes,    value, unit) {
    value = bytes / elapsed / 1000
    unit = "KB/s"
    if (value >= 999.5) { value /= 1000; unit = "MB/s" }
    if (value >= 999.5) { value /= 1000; unit = "GB/s" }
    return sprintf(value < 10 && value > 0 ? "%4.1f %s" : "%4.0f %s", value, unit)
  }
  BEGIN {
    if ((getline < state) > 0) {
      elapsed = now - $1
      while ((getline < state) > 0) { rx[$1] = $2; tx[$1] = $3 }
    }
    close(state)
    print now > state
  }
  # The link address is optional, so count byte columns from the right.
  $1 ~ /^en[0-9]+$/ && $3 ~ /^<Link#/ && NF >= 10 {
    down = $(NF-4)
    up = $(NF-1)
    if (down !~ /^[0-9]+$/ || up !~ /^[0-9]+$/) next
    print $1, down, up > state
    if ($1 in rx && down >= rx[$1] && up >= tx[$1]) {
      received += down - rx[$1]
      sent += up - tx[$1]
      valid = 1
    }
  }
  END {
    if (valid && elapsed > 0 && elapsed <= 10 && ENVIRON["SENDER"] != "system_woke")
      print rate(received) "|" rate(sent)
    else
      print "   — KB/s|   — KB/s"
  }
')
sketchybar --set "$NAME" icon="↓ ${rates%|*}" label="↑ ${rates#*|}"
