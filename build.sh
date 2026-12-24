#!/usr/bin/env bash
# Nine Blocks (Defold) build helper.
#
#   ./build.sh setup            download bob.jar for the pinned Defold version
#   ./build.sh assets [images|audio]   regenerate PNGs, atlas, sounds from source/
#   ./build.sh build            compile the project (fast check, no bundle)
#   ./build.sh lint             luacheck the Lua code (rules in .luacheckrc)
#   ./build.sh html5 [debug]    bundle for the web     -> dist/html5
#   ./build.sh site             html5 bundle laid out for Cloudflare -> dist/site
#   ./build.sh deploy           site, then publish it to slavshik.me/games/nineblocks-defold
#   ./build.sh macos [debug]    bundle a macOS app      -> dist/macos
#   ./build.sh run              bundle (debug) and launch the macOS app
#   ./build.sh ios [release]    bundle a signed iOS app (debug) -> dist/ios, install it if a device is connected
#   ./build.sh serve [port]     serve dist/html5 locally (default 8000)
#   ./build.sh clean
#
# Env: JAVA (default: the JDK bundled with /Applications/Defold.app, else java on PATH)
#      IOS_PROFILE  .mobileprovision (default: the only one in the project root)
#      IOS_IDENTITY codesigning identity (default: the keychain identity the profile accepts)
#      The bundle id comes from the profile's App ID unless that is a wildcard.
#      IOS_DEVICE   device id for install (default: the first connected iPhone)
set -euo pipefail

DEFOLD_VERSION="1.14.2"
DEFOLD_SHA="6e41e89fcfe6b560631b4387edbe3740c398f73c"

cd "$(dirname "$0")"
ROOT="$PWD"
BOB="$ROOT/.tools/bob-$DEFOLD_VERSION.jar"
TITLE="Nine Blocks" # macOS .app name
NAME="NineBlocks"   # html5 folder and executable name
DEMO_PATH="games/nineblocks-defold" # web demo's path on slavshik.me; routes are in wrangler.jsonc
WRANGLER="wrangler@4.131.2"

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

site() { # the web demo under its public path, plus a redirect from its first address
	bundle wasm-web wasm-web dist/html5 release
	rm -rf dist/site
	mkdir -p "dist/site/$DEMO_PATH"
	cp -R "dist/html5/$NAME/." "dist/site/$DEMO_PATH/"
	printf '%s\n' "/nineblocks-defold /$DEMO_PATH/ 301" "/nineblocks-defold/* /$DEMO_PATH/:splat 301" > dist/site/_redirects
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
	lint)
		command -v luacheck >/dev/null || { echo "luacheck not found: brew install luacheck" >&2; exit 1; }
		luacheck main
		;;
	html5) bundle wasm-web wasm-web dist/html5 "${1:-release}" ;;
	site) site ;;
	deploy) site; npx --yes "$WRANGLER" deploy ;;
	macos) bundle x86_64-macos "arm64-macos,x86_64-macos" dist/macos "${1:-release}" ;;
	run)
		bundle x86_64-macos "$(host_arch)" dist/macos-debug debug
		exec "dist/macos-debug/$TITLE.app/Contents/MacOS/$NAME" "$@"
		;;
	ios)
		profile="${IOS_PROFILE:-$(ls "$ROOT"/*.mobileprovision 2>/dev/null | head -1)}"
		[[ -f "$profile" ]] || { echo "No .mobileprovision: put one in the project root or set IOS_PROFILE" >&2; exit 1; }
		plist=$(mktemp); security cms -D -i "$profile" > "$plist" 2>/dev/null
		identity="${IOS_IDENTITY:-}"
		if [[ -z "$identity" ]]; then
			# the first keychain identity whose certificate is in the profile
			local_ids=$(security find-identity -v -p codesigning | awk '/^ *[0-9]+\)/ {print $2}')
			for i in 0 1 2 3 4 5 6 7 8 9; do
				sha=$(/usr/libexec/PlistBuddy -c "Print :DeveloperCertificates:$i" "$plist" 2>/dev/null \
					| openssl x509 -inform der -noout -fingerprint -sha1 2>/dev/null | sed 's/.*=//; s/://g') || break
				[[ -n "$sha" ]] || break
				if grep -qx "$sha" <<<"$local_ids"; then identity="$sha"; break; fi
			done
		fi
		[[ -n "$identity" ]] || { echo "No identity in the keychain matches $profile: import its .p12 or set IOS_IDENTITY" >&2; exit 1; }
		app_id=$(/usr/libexec/PlistBuddy -c 'Print :Entitlements:application-identifier' "$plist")
		rm -f "$plist"
		settings=()
		if [[ "${app_id#*.}" != *"*"* ]]; then
			ini="$ROOT/build/ios-settings.ini"; mkdir -p "$ROOT/build"
			printf '[ios]\nbundle_identifier = %s\n' "${app_id#*.}" > "$ini"
			settings=(--settings "$ini")
		fi
		variant="${1:-debug}"
		rm -rf dist/ios
		bob --platform arm64-ios --architectures arm64-ios --variant "$variant" \
			--identity "$identity" --mobileprovisioning "$profile" ${settings[@]+"${settings[@]}"} \
			--bundle-output dist/ios clean resolve build bundle
		app=$(ls -d dist/ios/*.app | head -1)
		echo "Bundled $variant -> $app"
		device="${IOS_DEVICE:-$(xcrun devicectl list devices 2>/dev/null | awk '/iPhone/ && / (connected|available)/ {for (i=1;i<=NF;i++) if ($i ~ /^[0-9A-F]{8}-/) {print $i; exit}}')}"
		if [[ -z "$device" ]]; then echo "No connected iPhone: connect and unlock it, then: xcrun devicectl device install app --device <id> \"$app\""; exit 0; fi
		xcrun devicectl device install app --device "$device" "$app"
		bundle_id=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Info.plist")
		xcrun devicectl device process launch --device "$device" "$bundle_id"
		;;
	serve) exec python3 -m http.server -d "dist/html5/$NAME" "${1:-8000}" ;;
	clean) rm -rf build dist .internal ;;
	*) sed -n '2,15p' "$0"; exit 1 ;;
esac
