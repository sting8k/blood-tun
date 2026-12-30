#!/bin/sh
# Opens a real TUN device inside a throwaway container network and pings through it.
D=$(cd "$(dirname "$0")" && pwd)     # needs tunping-linux here, see the README
docker run -d --rm --pull never --name bt-net --network none --cap-drop ALL --cap-add NET_ADMIN --cap-add NET_RAW alpine:3 sleep 60 >/dev/null
trap 'docker rm -f bt-net bt-tun >/dev/null 2>&1' EXIT
docker run -d --pull never --name bt-tun --network container:bt-net --device /dev/net/tun --cap-drop ALL --cap-add NET_ADMIN \
  -v $D:/w:ro debian:bookworm-slim /w/tunping-linux tun0 12 >/dev/null
sleep 1
docker exec bt-net sh -c 'ip addr add 192.0.2.1/24 dev tun0; ip link set tun0 up; ping -c 3 -W 2 192.0.2.2'
echo "== the name is taken"; docker run --rm --pull never --network container:bt-net --device /dev/net/tun --cap-drop ALL --cap-add NET_ADMIN -v $D:/w:ro debian:bookworm-slim /w/tunping-linux tun0 1 2>&1 | tail -1
echo "== no NET_ADMIN"; docker run --rm --pull never --network none --device /dev/net/tun --cap-drop ALL -v $D:/w:ro debian:bookworm-slim /w/tunping-linux tun0 1 2>&1 | tail -1
docker wait bt-tun; docker logs bt-tun
