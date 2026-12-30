#!/bin/bash
# Builds example/tunping-linux (arm64) on a Mac without ld.lld: Blood compiles, and gcc in an
# unprivileged container links. On Linux itself, `blood build` alone does it.
set -e
cd "$(dirname "$0")/.."
export LINK_DIR=$(mktemp -d); trap 'rm -rf "$LINK_DIR"' EXIT
cat > "$LINK_DIR/ld.lld" <<'LINK'
#!/bin/bash
n=0; libs=()
while [ $# -gt 0 ]; do
    case "$1" in
        -o) out=$2; shift ;;
        /*.o | /*.a) cp "$1" "$LINK_DIR/$(printf %04d $n).${1##*.}"; n=$((n + 1)) ;;
        -lgcc* | -lc) ;;
        -l*) libs+=("$1") ;;
    esac
    shift
done
docker run --rm --pull never --network none -v "$LINK_DIR:/w" -w /w golang:1.27-bookworm \
    sh -c "gcc -pie -Wl,--gc-sections -o out *.[oa] ${libs[*]}" >&2 && cp "$LINK_DIR/out" "$out"
LINK
chmod +x "$LINK_DIR/ld.lld"
PATH=$LINK_DIR:$PATH blood build tun_example.main --target linux-arm64 -o example/tunping-linux
