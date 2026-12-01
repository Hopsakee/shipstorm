#!/bin/sh
# Builds the game into stand-alone programs that run without Godot installed.
#
# What comes out, in the folder build/:
#   shipstorm.x86_64       the game for Linux (and the Steam Deck), one file
#   Shipstorm.exe          the game for Windows, one file
#   Shipstorm-linux.zip    the Linux file in a zip, which keeps it startable
#                          when copied through a USB stick or a cloud drive
#   Shipstorm-windows.zip  the Windows file in a zip
#
# The game reads its sound files straight from audio/ (see scripts/audio.gd).
# Left alone, Godot would pack its own converted copies of them instead, and
# the built game would be silent. So first every sound file is marked "keep as
# is" (a small .import note next to it, not kept in git), and Godot packs the
# files unchanged.
#
# Afterwards two checks run, and the script stops with an error if either fails:
#   - the Godot editor opens the finished Linux file and looks inside it:
#     every sound file must be there, whole, and the game must start and find
#     its sounds (see tools/check_export.gd);
#   - the built Linux program itself is started without graphics for a moment,
#     to show it boots on its own.
#
# Needs the pinned Godot version (4.7.2 stable) on the PATH as "godot" (or set
# GODOT=/path/to/godot), and its export templates installed once:
# in the editor, Editor > Manage Export Templates > Download and Install.
set -e
cd "$(dirname "$0")" || exit 1
GODOT="${GODOT:-godot}"
WANTED="4.7.2.stable"

version="$("$GODOT" --version)"
case "$version" in
	"$WANTED".*) ;;
	*) echo "This project is pinned to Godot $WANTED, but '$GODOT' is $version." >&2; exit 1 ;;
esac
templates="${XDG_DATA_HOME:-$HOME/.local/share}/godot/export_templates/$WANTED"
if [ ! -f "$templates/linux_release.x86_64" ] || [ ! -f "$templates/windows_release_x86_64.exe" ]; then
	echo "The export templates for Godot $WANTED are not installed (looked in $templates)." >&2
	echo "In the editor: Editor > Manage Export Templates > Download and Install." >&2
	exit 1
fi

rm -rf build
mkdir -p build

echo "== Marking the sound files to be packed as they are"
for sound in audio/*.wav audio/*.ogg; do
	printf '[remap]\n\nimporter="keep"\n' > "$sound.import"
done

# The same goes for the hull model: the game reads assets/hull.glb as it is.
for model in assets/*.glb; do
	printf '[remap]\n\nimporter="keep"\n' > "$model.import"
done

echo "== Preparing the project files"
"$GODOT" --headless --path . --import

echo "== Building for Linux"
"$GODOT" --headless --path . --export-release "Linux" build/shipstorm.x86_64
echo "== Building for Windows"
"$GODOT" --headless --path . --export-release "Windows" build/Shipstorm.exe
for file in build/shipstorm.x86_64 build/Shipstorm.exe; do
	if [ ! -s "$file" ]; then
		echo "Building $file failed." >&2
		exit 1
	fi
done
chmod +x build/shipstorm.x86_64

echo "== Looking inside the Linux build"
# Run from an empty folder, so only what is packed in the file can be seen.
here="$PWD"
empty="$(mktemp -d)"
(cd "$empty" && timeout 120 "$GODOT" --headless --main-pack "$here/build/shipstorm.x86_64" \
	-s "$here/tools/check_export.gd" -- "$here/audio") || { rm -rf "$empty"; exit 1; }
rm -rf "$empty"

echo "== Starting the Linux build on its own for a moment"
log="$(timeout 120 build/shipstorm.x86_64 --headless --quit-after 300 2>&1)" || {
	echo "$log"; echo "The built Linux program did not start and stop cleanly." >&2; exit 1; }
if echo "$log" | grep -q "ERROR"; then
	echo "$log"; echo "The built Linux program reported errors." >&2; exit 1
fi
echo "  it started, ran 300 steps and stopped without errors"

(cd build && zip -q Shipstorm-linux.zip shipstorm.x86_64 && zip -q Shipstorm-windows.zip Shipstorm.exe)

echo "== Done:"
ls -lh build
