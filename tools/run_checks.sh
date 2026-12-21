#!/bin/sh
# Runs the project's checks (tools/run_checks.gd) and prints a summary to paste back.
#   tools/run_checks.sh [path to Godot] [--full]
# Without a path it uses $GODOT, then "godot" on the PATH, then the macOS app.
case "${1:-}" in
	"" | --*) godot="${GODOT:-}" ;;
	*) godot="$1"; shift ;;
esac
if [ -z "$godot" ]; then
	if command -v godot >/dev/null 2>&1; then
		godot=godot
	else
		godot=/Applications/Godot.app/Contents/MacOS/Godot
	fi
fi
# Dragging the app into a macOS terminal gives the .app folder.
case "$godot" in
	*.app | *.app/) godot="${godot%/}/Contents/MacOS/Godot" ;;
esac
if ! command -v "$godot" >/dev/null 2>&1; then
	echo "Can't find Godot. Give its path: tools/run_checks.sh /path/to/godot"
	exit 1
fi
cd "$(dirname "$0")/.." || exit 1
mkdir -p build/checks
rm -f build/checks/summary.txt
echo "Running the checks. This takes a minute or two, and the summary appears here."
"$godot" --headless --path . -s res://tools/run_checks.gd -- "$@" >build/checks/all.log 2>&1
code=$?
if [ -f build/checks/summary.txt ]; then
	cat build/checks/summary.txt
else
	echo "The checks did not finish. The end of build/checks/all.log:"
	tail -n 20 build/checks/all.log
fi
exit $code
