# Sourced by tools/build-core.sh. Every build of a game is signed with that game's one key, so a headset always takes
# the next version as an update (an APK signed with another key is refused until the game is uninstalled by hand).
# It is easy to sign two versions with different keys by accident, and then headsets refuse the second.
#
# The key lives on the build PC in C:\GameDev\signing-keys\<game id>.keystore (README.txt there), never in Git. The
# build stops if the key isn't there or isn't the one every published version of this game uses.
#
# A new game, before its first Core Launcher build:
#   1. Make its key once, on the build PC, in C:\GameDev\signing-keys (Git Bash; keytool comes with the JDK):
#        keytool -genkeypair -keystore <game id>.keystore -storepass android -alias androiddebugkey \
#          -keypass android -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Android Debug,O=Android,C=US"
#   2. Run tools/build-core.sh once: it stops and prints the key's fingerprint.
#   3. Put that fingerprint in KEY_SHA256 below and commit it. From then on every build checks it.
# A game that already shipped with another key (an older game signed with the PC's Godot debug key) puts a copy of
# that key in the folder under the game's id and its fingerprint below, so nothing changes for the headsets.
KEY_NAME="${GAME_ID:?source tools/game-info.sh first}"
KEY_SHA256=""   # this game's key, set once (step 3 above); empty until its first build
KEYS_DIR="${SIGNING_KEYS:-}"
if [ -z "$KEYS_DIR" ]; then
	for d in /c/GameDev/signing-keys C:/GameDev/signing-keys "$HOME/signing-keys"; do
		if [ -d "$d" ]; then KEYS_DIR="$d"; break; fi
	done
fi
KEYSTORE="${KEYS_DIR:-C:/GameDev/signing-keys}/$KEY_NAME.keystore"
if [ ! -f "$KEYSTORE" ]; then
	echo "No signing key at $KEYSTORE. Copy $KEY_NAME.keystore from C:\\GameDev\\signing-keys on the build PC (or set"
	echo "SIGNING_KEYS to its folder). A new game makes its key once: see the top of tools/signing-key.sh."
	exit 3
fi
KEYTOOL="$(command -v keytool || true)"
for k in "${JAVA_HOME:-}/bin/keytool" "${JAVA_HOME:-}/bin/keytool.exe"; do
	if [ -z "$KEYTOOL" ] && [ -x "$k" ]; then KEYTOOL="$k"; fi
done
if [ -z "$KEYTOOL" ]; then
	echo "Can't check the signing key: keytool (from the JDK) isn't on PATH or in JAVA_HOME."
	exit 3
fi
GOT="$("$KEYTOOL" -list -v -keystore "$KEYSTORE" -storepass android -alias androiddebugkey 2>/dev/null | grep -m1 'SHA256:' | awk '{print $2}' | tr -d ':' | tr 'A-F' 'a-f')"
if [ -z "$KEY_SHA256" ]; then
	echo "This game's key has no fingerprint written down yet. $KEYSTORE is ${GOT:-unreadable}."
	echo "If this is the key every build of $GAME_TITLE should use, put it in KEY_SHA256 in tools/signing-key.sh, commit, and build again."
	exit 3
fi
if [ "$GOT" != "$KEY_SHA256" ]; then
	echo "$KEYSTORE is the wrong key (${GOT:-unreadable}, should be $KEY_SHA256). Headsets would refuse this build as an update, so it isn't built."
	exit 3
fi
# Godot is a Windows program on the build PC, so it gets a Windows path.
if command -v cygpath >/dev/null 2>&1; then KEYSTORE="$(cygpath -m "$KEYSTORE")"; fi
export GODOT_ANDROID_KEYSTORE_DEBUG_PATH="$KEYSTORE"
export GODOT_ANDROID_KEYSTORE_DEBUG_USER=androiddebugkey
export GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD=android
echo "Signing with the $KEY_NAME key ($KEY_SHA256)"
