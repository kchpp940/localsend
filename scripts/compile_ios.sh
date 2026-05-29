# UNCOMMENT THESE LINES TO BUILD FROM LATEST COMMIT
# git reset --hard origin/main
# git pull

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
echo "Running preflight check (ios/ipa)..."
"$SCRIPT_DIR/preflight.sh" ios ipa

cd app
fvm flutter clean
fvm flutter pub get
fvm flutter precache --ios
(
	cd ios
	pod update
)
fvm flutter build ipa
cd ..