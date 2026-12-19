#!/usr/bin/env bash
# Nine Blocks (Defold) build helper.
#
#   ./build.sh setup            download bob.jar for the pinned Defold version
#   ./build.sh assets [images|audio]   regenerate PNGs, atlas, sounds from source/
#   ./build.sh build            compile the project (fast check, no bundle)
#   ./build.sh html5 [debug]    bundle for the web     -> dist/html5
#   ./build.sh macos [debug]    bundle a macOS app      -> dist/macos
#   ./build.sh run              bundle (debug) and launch the macOS app
#   ./build.sh serve [port]     serve dist/html5 locally (default 8000)
#   ./build.sh clean
#
# Env: JAVA (default: the JDK bundled with /Applications/Defold.app, else java on PATH)
set -euo pipefail

DEFOLD_VERSION="1.14.2"
DEFOLD_SHA="6e41e89fcfe6b560631b4387edbe3740c398f73c"

cd "$(dirname "$0")"
ROOT="$PWD"
BOB="$ROOT/.tools/bob-$DEFOLD_VERSION.jar"
TITLE="Nine Blocks" # macOS .app name
NAME="NineBlocks"   # html5 folder and executable name

find_java() {
	if [[ -n "${JAVA:-}" ]]; then echo "$JAVA"; return; fi
	local bundled
	bundled=$(ls -d /Applications/Defold.app/Contents/Resources/packages/jdk-*/bin/java 2>/dev/null | tail -1 || true)
	if [[ -n "$bundled" ]]; then echo "$bundled"; return; fi
	command -v java || { echo "No Java found: install JDK 21+ or set JAVA=" >&2; exit 1; }
}

setup() {
	if [[ -f "$BOB" ]]; then return; fi
	mkdir -p "$ROOT/.tools"
	echo "Downloading bob.jar $DEFOLD_VERSION…"
	curl -fL --progress-bar -o "$BOB.part" "https://d.defold.com/archive/stable/$DEFOLD_SHA/bob/bob.jar"
	mv "$BOB.part" "$BOB"
}

bob() {
	setup
	"$(find_java)" -jar "$BOB" --root "$ROOT" "$@"
}

host_arch() {
	[[ "$(uname -m)" == "arm64" ]] && echo "arm64-macos" || echo "x86_64-macos"
}

bundle() { # platform architectures out variant
	local variant="${4:-release}"
	rm -rf "$3"
	bob --platform "$1" --architectures "$2" --variant "$variant" \
		--bundle-output "$3" clean resolve build bundle
	echo "Bundled $variant -> $3"
}

cmd="${1:-build}"
shift || true
case "$cmd" in
	setup) setup; "$(find_java)" -jar "$BOB" --version ;;
	assets)
		[[ -d tools/node_modules ]] || (cd tools && npm ci --no-fund --no-audit)
		node tools/build-assets.mjs "$@"
		;;
	build) bob --variant debug resolve build ;;
	html5) bundle wasm-web wasm-web dist/html5 "${1:-release}" ;;
	macos) bundle x86_64-macos "arm64-macos,x86_64-macos" dist/macos "${1:-release}" ;;
	run)
		bundle x86_64-macos "$(host_arch)" dist/macos-debug debug
		exec "dist/macos-debug/$TITLE.app/Contents/MacOS/$NAME"
		;;
	serve) exec python3 -m http.server -d "dist/html5/$NAME" "${1:-8000}" ;;
	clean) rm -rf build dist .internal ;;
	*) sed -n '2,13p' "$0"; exit 1 ;;
esac
