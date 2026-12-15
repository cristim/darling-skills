#!/bin/bash
# audio-capture.sh <out.raw> <command...>: record what <command> plays.
#
# Loads a PulseAudio null sink, makes it the default sink while <command> runs,
# records its monitor as raw s16le mono 44100 Hz into <out.raw>, then restores
# the old default sink and unloads the sink. Only module-null-sink is needed
# (Darling's tests/coreaudio/fixture.sh also loads a null source, which some
# PipeWire setups refuse: "module-null-source: No such entity"). The launcher
# does not pass PULSE_SINK into the guest, so the default sink is the way to
# route a guest program's output.
#
# <command> is run as given, e.g.
#   audio-capture.sh cap.raw timeout -s KILL 60 darling shell afplay /Volumes/SystemRoot$PWD/ramp.wav
# Host audio of other programs also goes to the null sink while it runs.
set -u
OUT=${1:?usage: audio-capture.sh <out.raw> <command...>}
shift
[ $# -gt 0 ] || { echo "usage: audio-capture.sh <out.raw> <command...>" >&2; exit 2; }
SINK=darling-test-sink
OLD_SINK=$(pactl get-default-sink) || exit 1
PAREC=
MODULE=

cleanup() {
	[ -n "$PAREC" ] && kill "$PAREC" 2>/dev/null
	pactl set-default-sink "$OLD_SINK"
	[ -n "$MODULE" ] && pactl unload-module "$MODULE"
}
trap cleanup EXIT

MODULE=$(pactl load-module module-null-sink sink_name=$SINK sink_properties=device.description=DarlingTestSink) || { MODULE=; exit 1; }
pactl set-default-sink $SINK
parec -d $SINK.monitor --format=s16le --rate=44100 --channels=1 --raw > "$OUT" &
PAREC=$!
# the monitor needs a moment before it delivers data
sleep 1
"$@"
RC=$?
# let the sink render what the player handed over before it exited
sleep 1
echo "command rc=$RC, capture in $OUT"
exit $RC
