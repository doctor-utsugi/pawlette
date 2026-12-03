package com.godot.game;

import android.os.Build;
import android.view.MotionEvent;

import java.util.Arrays;

/**
 * Every stylus sample, straight from the MotionEvents, for the canvas to drain
 * once per frame. Godot's own input path keeps only the newest sample of each
 * event and drops its timestamp; this keeps the batched history, the real
 * event times and, separately, the system's prediction of where the pen goes
 * next.
 *
 * Records are flat doubles, STRIDE per sample:
 *   kind, time ms, x, y, pressure, tilt x, tilt y, eraser (0/1), button state
 * A BUTTON record is the side button pressed, hovering or touching.
 * Called from GDScript through JavaClassWrapper, which maps double[] to
 * PackedFloat64Array.
 *
 * Fingers come through here too, every pointer of every event, for the same
 * reason: Godot routes finger moves through Android's gesture detectors and
 * sends no drags at all while a pinch is under way. Finger records are
 * FINGER_STRIDE doubles: kind, pointer id, x, y.
 */
public final class PenChannel {
	public static final int STRIDE = 9;
	public static final int DOWN = 0;
	public static final int MOVE = 1;
	public static final int UP = 2;
	public static final int CANCEL = 3;
	public static final int BUTTON = 4;
	public static final int HOVER = 5;  // the pen over the screen, not touching
	public static final int HOVER_EXIT = 6;

	public static final int FINGER_STRIDE = 5;  // kind, id, x, y, touch size (major axis, px)
	static final float PALM_SIZE = 100000f;  // a contact Android marked as a palm: no fingertip is near it
	// Android 13's MotionEvent.TOOL_TYPE_PALM and FLAG_CANCELED, by value: the
	// SDK this builds against may not name them, and older systems never send them.
	static final int TOOL_TYPE_PALM = 5;
	static final int FLAG_CANCELED = 0x20;

	private static double[] buffer = new double[STRIDE * 1024];
	private static double[] fingers = new double[FINGER_STRIDE * 256];
	private static int fingerLength = 0;
	private static int length = 0;
	private static double[] prediction = new double[0];
	private static boolean seen = false;

	private PenChannel() {}

	/** True once a stylus has been seen, so the canvas knows to listen here. */
	public static synchronized boolean active() {
		return seen;
	}

	/** Every sample since the previous call. */
	public static synchronized double[] drain() {
		double[] out = Arrays.copyOf(buffer, length);
		length = 0;
		return out;
	}

	/** Every finger record since the previous call. */
	public static synchronized double[] drainFingers() {
		double[] out = Arrays.copyOf(fingers, fingerLength);
		fingerLength = 0;
		return out;
	}

	static synchronized void recordFingers(MotionEvent event) {
		int action = event.getActionMasked();
		int changed = event.getActionIndex();
		for (int p = 0; p < event.getPointerCount(); p++) {
			int kind = MOVE;
			if (action == MotionEvent.ACTION_CANCEL) {
				kind = CANCEL;
			} else if (p == changed && (action == MotionEvent.ACTION_DOWN || action == MotionEvent.ACTION_POINTER_DOWN)) {
				kind = DOWN;
			} else if (p == changed && (action == MotionEvent.ACTION_UP || action == MotionEvent.ACTION_POINTER_UP)) {
				kind = UP;
			} else if (action != MotionEvent.ACTION_MOVE) {
				continue; // another pointer's down or up: this one did not move
			}
			if (fingerLength + FINGER_STRIDE > fingers.length) {
				fingers = Arrays.copyOf(fingers, fingers.length * 2);
			}
			fingers[fingerLength++] = kind;
			fingers[fingerLength++] = event.getPointerId(p);
			fingers[fingerLength++] = event.getX(p);
			fingers[fingerLength++] = event.getY(p);
			// A palm or a fist is far bigger than a fingertip. Android 13 and later
			// also say so outright: a palm tool, or a pointer cancelled (lifted or
			// the gesture dropped) because the system judged it a palm. Either is
			// sent as a huge contact, which Godot sets aside as a palm.
			float size = event.getTouchMajor(p);
			boolean cancelled = (kind == UP || kind == CANCEL) && (event.getFlags() & FLAG_CANCELED) != 0;
			if (event.getToolType(p) == TOOL_TYPE_PALM || cancelled) {
				size = PALM_SIZE;
			}
			fingers[fingerLength++] = size;
		}
	}

	/** The latest predicted sample (one record), or empty when there is none. */
	public static synchronized double[] predicted() {
		return prediction;
	}

	static synchronized void record(MotionEvent event) {
		seen = true;
		int kind;
		switch (event.getActionMasked()) {
			case MotionEvent.ACTION_DOWN:
				kind = DOWN;
				break;
			case MotionEvent.ACTION_UP:
				kind = UP;
				break;
			case MotionEvent.ACTION_CANCEL:
				kind = CANCEL;
				break;
			default:
				kind = MOVE;
		}
		boolean eraser = event.getToolType(0) == MotionEvent.TOOL_TYPE_ERASER;
		int buttons = event.getButtonState();
		for (int h = 0; h < event.getHistorySize(); h++) {
			put(MOVE, historicalTime(event, h), event.getHistoricalX(h), event.getHistoricalY(h),
					event.getHistoricalPressure(h), event.getHistoricalAxisValue(MotionEvent.AXIS_TILT, h),
					event.getHistoricalOrientation(h), eraser, buttons);
		}
		put(kind, time(event), event.getX(), event.getY(), event.getPressure(),
				event.getAxisValue(MotionEvent.AXIS_TILT), event.getOrientation(), eraser, buttons);
		if (kind != MOVE) {
			prediction = new double[0];
		}
	}

	/** The pen moving over the screen without touching it, or leaving it. */
	static synchronized void recordHover(MotionEvent event) {
		seen = true;
		int kind = event.getActionMasked() == MotionEvent.ACTION_HOVER_EXIT ? HOVER_EXIT : HOVER;
		put(kind, time(event), event.getX(), event.getY(), 0f, 0f, 0f,
				event.getToolType(0) == MotionEvent.TOOL_TYPE_ERASER, event.getButtonState());
	}

	/** The side button went down; where the pen was, hovering or not. */
	static synchronized void recordButton(MotionEvent event) {
		seen = true;
		put(BUTTON, time(event), event.getX(), event.getY(), 0f, 0f, 0f, false, event.getButtonState());
	}

	static synchronized void setPrediction(MotionEvent predicted) {
		if (predicted == null) {
			prediction = new double[0];
			return;
		}
		prediction = new double[] { MOVE, time(predicted), predicted.getX(), predicted.getY(),
			predicted.getPressure(), 0, 0, 0, 0 };
	}

	/** Event time in milliseconds, sub-millisecond where the platform has it. */
	static double time(MotionEvent e) {
		return Build.VERSION.SDK_INT >= 34 ? e.getEventTimeNanos() / 1e6 : e.getEventTime();
	}

	static double historicalTime(MotionEvent e, int h) {
		return Build.VERSION.SDK_INT >= 34 ? e.getHistoricalEventTimeNanos(h) / 1e6 : e.getHistoricalEventTime(h);
	}

	private static void put(int kind, double time, float x, float y, float pressure, float tilt, float orientation,
			boolean eraser, int buttons) {
		if (length + STRIDE > buffer.length) {
			buffer = Arrays.copyOf(buffer, buffer.length * 2);
		}
		// Same convention as Godot's own tilt: a unit-ish vector, zero when upright.
		double lean = Math.sin(tilt);
		buffer[length++] = kind;
		buffer[length++] = time;
		buffer[length++] = x;
		buffer[length++] = y;
		buffer[length++] = pressure;
		buffer[length++] = -Math.sin(orientation) * lean;
		buffer[length++] = Math.cos(orientation) * lean;
		buffer[length++] = eraser ? 1 : 0;
		buffer[length++] = buttons;
	}
}
