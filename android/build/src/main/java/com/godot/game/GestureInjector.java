package com.godot.game;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.os.Handler;
import android.os.Looper;
import android.os.SystemClock;
import android.view.InputDevice;
import android.view.MotionEvent;
import android.view.View;

/**
 * Debug builds only: multi-finger gestures on demand, for e2e.py. The shell
 * may not write to the touchscreen device and `input` drives one pointer, so
 * the Activity synthesizes the MotionEvents itself and dispatches them as if
 * they came from the screen.
 *
 *   adb shell am broadcast -p com.doctorutsugi.pawlette -a com.doctorutsugi.pawlette.GESTURE \
 *       --es paths "x0,y0,x1,y1;x0,y0,x1,y1" --ei steps 12 --ei step_ms 16
 *
 * Each path is one finger moving from (x0, y0) to (x1, y1) in screen pixels;
 * all fingers go down together, move together and lift together.
 */
final class GestureInjector extends BroadcastReceiver {
	static final String ACTION = "com.doctorutsugi.pawlette.GESTURE";

	private final View target;
	private final Handler handler = new Handler(Looper.getMainLooper());

	GestureInjector(View target) {
		this.target = target;
	}

	@Override
	public void onReceive(Context context, Intent intent) {
		if (intent.hasExtra("pen_button")) {
			pressPenButton(intent.getStringExtra("pen_button"));
			return;
		}
		if (intent.hasExtra("pen")) {
			playPen(intent.getStringExtra("pen"));
			return;
		}
		String[] specs = intent.getStringExtra("paths").split(";");
		int steps = intent.getIntExtra("steps", 12);
		int stepMs = intent.getIntExtra("step_ms", 16);
		float[][] paths = new float[specs.length][];
		for (int i = 0; i < specs.length; i++) {
			String[] v = specs[i].split(",");
			paths[i] = new float[] { Float.parseFloat(v[0]), Float.parseFloat(v[1]), Float.parseFloat(v[2]),
				Float.parseFloat(v[3]) };
		}
		long down = SystemClock.uptimeMillis();
		int n = paths.length;
		// Fingers go down one by one, move together, and lift one by one.
		for (int i = 0; i < n; i++) {
			int action = i == 0 ? MotionEvent.ACTION_DOWN
								: MotionEvent.ACTION_POINTER_DOWN | (i << MotionEvent.ACTION_POINTER_INDEX_SHIFT);
			post(down, 0, action, paths, i + 1, 0f);
		}
		for (int k = 1; k <= steps; k++) {
			post(down, k * stepMs, MotionEvent.ACTION_MOVE, paths, n, (float) k / steps);
		}
		for (int i = n - 1; i >= 0; i--) {
			int action = i == 0 ? MotionEvent.ACTION_UP
								: MotionEvent.ACTION_POINTER_UP | (i << MotionEvent.ACTION_POINTER_INDEX_SHIFT);
			post(down, (steps + 1) * stepMs, action, paths, i + 1, 1f);
		}
	}

	/**
	 * The pen's side button, pressed while hovering at "x,y":
	 *   --es pen_button 1200,700
	 */
	private void pressPenButton(String at) {
		String[] v = at.split(",");
		handler.post(() -> {
			long now = SystemClock.uptimeMillis();
			MotionEvent.PointerProperties[] props = { new MotionEvent.PointerProperties() };
			props[0].id = 0;
			props[0].toolType = MotionEvent.TOOL_TYPE_STYLUS;
			MotionEvent.PointerCoords[] coords = { new MotionEvent.PointerCoords() };
			coords[0].x = Float.parseFloat(v[0]);
			coords[0].y = Float.parseFloat(v[1]);
			MotionEvent e = MotionEvent.obtain(now, now, MotionEvent.ACTION_BUTTON_PRESS, 1, props, coords, 0,
					MotionEvent.BUTTON_STYLUS_PRIMARY, 1f, 1f, 0, 0, InputDevice.SOURCE_STYLUS, 0);
			target.dispatchGenericMotionEvent(e);
			e.recycle();
		});
	}

	/**
	 * A pen's own events in order, hover, buttons and eraser end included:
	 *   --es pen "wait_ms action buttons tool x y pressure;..."  (MotionEvent's own values)
	 */
	private void playPen(String script) {
		long at = SystemClock.uptimeMillis();
		long down = at;
		for (String step : script.split(";")) {
			String[] v = step.trim().split(" ");
			at += Long.parseLong(v[0]);
			int action = Integer.parseInt(v[1]);
			if (action == MotionEvent.ACTION_DOWN) {
				down = at;
			}
			long started = down;
			long now = at;
			handler.postAtTime(() -> {
				MotionEvent.PointerProperties[] props = { new MotionEvent.PointerProperties() };
				props[0].id = 0;
				props[0].toolType = Integer.parseInt(v[3]);
				MotionEvent.PointerCoords[] coords = { new MotionEvent.PointerCoords() };
				coords[0].x = Float.parseFloat(v[4]);
				coords[0].y = Float.parseFloat(v[5]);
				coords[0].pressure = Float.parseFloat(v[6]);
				MotionEvent e = MotionEvent.obtain(started, now, action, 1, props, coords, 0, Integer.parseInt(v[2]), 1f, 1f,
						0, 0, InputDevice.SOURCE_STYLUS | InputDevice.SOURCE_TOUCHSCREEN, 0);
				if (action <= MotionEvent.ACTION_CANCEL) {
					target.dispatchTouchEvent(e);
				} else {
					target.dispatchGenericMotionEvent(e);
				}
				e.recycle();
			}, at);
		}
	}

	private void post(long down, long at, int action, float[][] paths, int count, float f) {
		handler.postAtTime(() -> {
			MotionEvent.PointerProperties[] props = new MotionEvent.PointerProperties[count];
			MotionEvent.PointerCoords[] coords = new MotionEvent.PointerCoords[count];
			for (int i = 0; i < count; i++) {
				props[i] = new MotionEvent.PointerProperties();
				props[i].id = i;
				props[i].toolType = MotionEvent.TOOL_TYPE_FINGER;
				coords[i] = new MotionEvent.PointerCoords();
				coords[i].x = paths[i][0] + (paths[i][2] - paths[i][0]) * f;
				coords[i].y = paths[i][1] + (paths[i][3] - paths[i][1]) * f;
				coords[i].pressure = 1f;
				coords[i].size = 0.05f;
			}
			MotionEvent e = MotionEvent.obtain(down, down + at, action, count, props, coords, 0, 0, 1f, 1f, 0, 0,
					InputDevice.SOURCE_TOUCHSCREEN, 0);
			target.dispatchTouchEvent(e);
			e.recycle();
		}, down + at);
	}
}
