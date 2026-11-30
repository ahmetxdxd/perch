#!/usr/bin/env bash
# Builds Perch and installs it for the current user.
#
#   ./install.sh               build, install and start
#   ./install.sh --no-start    build and install only
#   ./install.sh --uninstall   remove everything except settings and data
set -euo pipefail

cd "$(dirname "$(readlink -f "$0")")"
prefix="${PREFIX:-$HOME/.local}"
bin="$prefix/bin"
units="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
programs=(perch perchd perch-hook)
start=1

die() { echo "install.sh: $*" >&2; exit 1; }

# Writes a file from packaging/ with the real path of the programs.
place() {
    mkdir -p "$(dirname "$2")"
    sed "s|@BINDIR@|$bin|g" "$1" > "$2"
}

uninstall() {
    systemctl --user disable --now perch.service perchd.service 2>/dev/null || true
    if [[ -x "$bin/perch-hook" ]]; then
        "$bin/perch-hook" uninstall-claude || true
        "$bin/perch-hook" uninstall-codex || true
    fi
    rm -f "${programs[@]/#/$bin/}" "$units"/perch.service "$units"/perchd.service \
        "$prefix/share/applications/perch.desktop" \
        "$prefix/share/icons/hicolor/scalable/apps/perch.svg"
    systemctl --user daemon-reload 2>/dev/null || true
    echo "Perch was removed. Settings (~/.config/perch) and data (~/.local/share/perch) are still there."
}

case "${1:-}" in
    "") ;;
    --no-start) start=0 ;;
    --uninstall) uninstall; exit ;;
    *) sed -n '2,6s/^# \{0,1\}//p' "$0"; exit 2 ;;
esac

for tool in cargo cmake; do
    command -v "$tool" >/dev/null || die "$tool is missing, see README.md"
done
[[ "$bin" != *" "* ]] || die "the path $bin contains a space, choose another PREFIX"

generator=()
command -v ninja >/dev/null && [[ ! -f build/CMakeCache.txt ]] && generator=(-G Ninja)
cargo build --release
cmake -S ui -B build "${generator[@]}" -DCMAKE_BUILD_TYPE=Release -DBUILD_TESTING=OFF >/dev/null
cmake --build build --parallel

# New files replace the old ones, so that running programs are not disturbed.
install -Dm755 -t "$bin" build/perch target/release/perchd target/release/perch-hook
place packaging/perch.desktop "$prefix/share/applications/perch.desktop"
place packaging/systemd/perch.service "$units/perch.service"
place packaging/systemd/perchd.service "$units/perchd.service"
install -Dm644 packaging/perch.svg "$prefix/share/icons/hicolor/scalable/apps/perch.svg"
systemctl --user daemon-reload

if (( start )); then
    systemctl --user enable perchd.service perch.service
    systemctl --user restart perchd.service perch.service
fi
echo
echo "Perch is installed in $bin."
echo "Connect your agents in Settings > Agents, or with: perch-hook install-claude --statusline"
