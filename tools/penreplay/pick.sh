#!/bin/sh
# Picks a brush in Pawlette on the tablet by its row's name (as the app
# reports it: PENUI Brush_<Name>), scrolling the brush list until the row
# is in its upper part (in sight whatever the panel shows under the list),
# then taps it. A last row, that no scroll brings higher, is taken where it
# rests. Prints the row's y, or nothing if not found.
A=${ADB:-adb}
name=$1
$A logcat -c
for i in 1 2 3 4 5; do $A shell input swipe 315 200 315 360 400; sleep 0.4; done  # to the top
sleep 0.6
y=$($A logcat -d | grep -E "PENUI Brush_$name " | tail -1 | awk '{print $11}')
if [ -n "$y" ] && [ "$y" -ge 195 ] && [ "$y" -le 330 ]; then  # a top row: in sight from the start
	$A shell input tap 315 "$y"
	echo "$y"
	exit 0
fi
prev=""
for i in $(seq 1 14); do
	$A logcat -c
	$A shell input swipe 315 300 315 250 500
	sleep 1.0
	y=$($A logcat -d | grep -E "PENUI Brush_$name " | tail -1 | awk '{print $11}')
	[ -z "$y" ] && y=$prev  # the list did not move: no report; the row is where it was
	if [ -n "$y" ] && [ "$y" -ge 195 ] && { [ "$y" -le 330 ] || { [ "$y" = "$prev" ] && [ "$y" -le 445 ]; }; }; then
		$A shell input tap 315 "$y"
		echo "$y"
		exit 0
	fi
	prev=$y
done
exit 1
