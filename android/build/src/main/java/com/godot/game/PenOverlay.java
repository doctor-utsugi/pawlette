package com.godot.game;

import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.PorterDuff;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;
import android.util.Log;
import android.view.MotionEvent;
import android.view.SurfaceView;

import androidx.annotation.NonNull;
import androidx.annotation.RequiresApi;
import androidx.graphics.lowlatency.CanvasFrontBufferedRenderer;

import java.util.Arrays;
import java.util.Collection;

/** Experimental: the wet stroke drawn into Android's front buffer from the pen's own events, ahead of Godot's frame.
 * arm(): r, g, b, pressure floor, easing, 6 stabilizer values, 4 page corners (screen px), radii by pressure; empty disarms. */
public final class PenOverlay {
	private static final String TAG = "PENFRONT";
	private static final int STAB = 5;  // where arm()'s stabilizer values begin
	private static final int PAGE = 11;  // and its page corners
	private static final int HEAD = 19;  // values in arm()'s data ahead of the radii
	private static final float INSIDE = 0.85f;  // of Godot's width
	private static final long LINGER_MS = 80;  // after the lift: Godot's last frames are on their way
	private static final double TAIL_MS = 70;  // only the stretch Godot has not shown yet: its smoother curve is the rest

	private static final Handler ui = new Handler(Looper.getMainLooper());
	private static SurfaceView surface;
	private static Object renderer;  // typed Object: the class needs Android 10

	// The stroke under the pen (UI thread only): x, y, raw pressure per sample.
	private static float[] samples = new float[3 * 1024];
	private static double[] times = new double[1024];  // ms
	private static float[] steady = new float[3 * 1024];  // x, y, radius per sample, after the stabilizer
	private static int count = 0;
	private static int drawn = 0;
	private static boolean down = false;
	private static double[] style;
	private static float eased = -1f;
	private static double ex, ey, ex1, ey1, er, er1;  // position and radius, after two stages and after one
	private static double rawX, rawY, speed, euroTime, startTime;
	private static float lastX, lastY, lastRadius;

	private PenOverlay() {}

	static void attach(SurfaceView view) {
		surface = view;
		renderer = null;
	}

	/** From the canvas, on Godot's thread, once it has started a stroke the overlay can match. */
	public static void arm(double[] data) {
		final double[] copy = data.clone();
		ui.post(() -> {
			if (!down || Build.VERSION.SDK_INT < 29 || surface == null) {
				return;
			}
			if (copy.length == 0) {
				style = null;
				clear();
				return;
			}
			style = copy;
			draw();
		});
	}

	/** Every stylus touch event, on the UI thread. */
	static void record(MotionEvent event) {
		switch (event.getActionMasked()) {
			case MotionEvent.ACTION_DOWN:
				ui.removeCallbacks(PenOverlay::clear);
				clear();
				down = true;
				count = 0;
				drawn = 0;
				style = null;
				eased = -1f;
				add(event.getX(), event.getY(), event.getPressure(), PenChannel.time(event));
				break;
			case MotionEvent.ACTION_MOVE:
				if (down) {
					for (int h = 0; h < event.getHistorySize(); h++) {
						add(event.getHistoricalX(h), event.getHistoricalY(h), event.getHistoricalPressure(h),
								PenChannel.historicalTime(event, h));
					}
					add(event.getX(), event.getY(), event.getPressure(), PenChannel.time(event));
					draw();
				}
				break;
			default:
				down = false;
				if (style != null) {
					style = null;
					ui.postDelayed(PenOverlay::clear, LINGER_MS);
				}
		}
	}

	private static void add(float x, float y, float pressure, double time) {
		if (count == times.length) {
			samples = Arrays.copyOf(samples, samples.length * 2);
			times = Arrays.copyOf(times, times.length * 2);
			steady = Arrays.copyOf(steady, steady.length * 2);
		}
		times[count] = time;
		samples[3 * count] = x;
		samples[3 * count + 1] = y;
		samples[3 * count + 2] = pressure;
		count++;
	}

	private static float radius(float pressure) {
		float floor = (float) style[3];
		float keep = (float) style[4];
		float p = pressure;
		if (floor > 0f) {
			p = Math.max(0.001f, Math.min(1f, (p - floor) / (1f - floor)));
		}
		if (keep > 0f) {
			eased = eased < 0f ? p : eased + (p - eased) * (1f - keep);
			p = eased;
		}
		int steps = style.length - HEAD - 1;
		float at = Math.max(0f, Math.min(1f, p)) * steps;
		int i = Math.min((int) at, steps - 1);
		return (float) (style[HEAD + i] + (style[HEAD + i + 1] - style[HEAD + i]) * (at - i)) * INSIDE;
	}

	/** Sample k through the stabilizer (Stabilizer._steady, in screen px), into lastX, lastY, lastRadius.
	 * style[STAB..]: strength, time constant (ms), ramp (ms), -, -, adjust by speed. */
	private static void step(int k) {
		float x = samples[3 * k];
		float y = samples[3 * k + 1];
		float r = radius(samples[3 * k + 2]);
		if (k == 0 || style[STAB] == 0) {
			ex = ex1 = rawX = x;
			ey = ey1 = rawY = y;
			er = er1 = r;
			speed = 0;
			euroTime = startTime = times[k];
		} else {
			double dt = Math.max(times[k] - euroTime, 0.5);
			if (k == 1 && dt > 100) {
				startTime = times[k];
			}
			euroTime = Math.max(euroTime, times[k]);
			speed += (Math.hypot(x - rawX, y - rawY) / dt - speed) * 0.3;  // px a ms
			rawX = x;
			rawY = y;
			double tau = style[STAB + 1] * Math.min(1.0, Math.max(0.0, (times[k] - startTime) / style[STAB + 2]));
			if (style[STAB + 5] != 0) {
				tau *= 1.0 - 0.75 * Math.min(speed / 3.0, 1.0);
			}
			double a = dt / (tau + dt);
			ex1 += (x - ex1) * a;
			ey1 += (y - ey1) * a;
			ex += (ex1 - ex) * a;
			ey += (ey1 - ey) * a;
			er1 += (r - er1) * a;
			er += (er1 - er) * a;
		}
		lastX = (float) ex;
		lastY = (float) ey;
		lastRadius = (float) er;
	}

	/** The samples not drawn yet, as one batch for the front buffer. */
	@RequiresApi(29)
	private static void draw() {
		if (style == null || count - drawn < 1) {
			return;
		}
		CanvasFrontBufferedRenderer<Batch> front = front();
		if (front == null || !front.isValid()) {
			return;
		}
		for (int k = drawn; k < count; k++) {
			step(k);
			steady[3 * k] = lastX;
			steady[3 * k + 1] = lastY;
			steady[3 * k + 2] = lastRadius;
		}
		drawn = count;
		int from = count - 1;
		while (from > 0 && times[from - 1] >= times[count - 1] - TAIL_MS) {
			from--;
		}
		from = Math.max(0, from - 1);
		Batch batch = new Batch();
		batch.color = Color.rgb((int) Math.round(style[0] * 255), (int) Math.round(style[1] * 255),
				(int) Math.round(style[2] * 255));
		batch.lines = new float[Math.max(count - 1 - from, 0) * 5];
		int n = 0;
		for (int k = from + 1; k < count; k++) {
			batch.lines[n++] = steady[3 * (k - 1)];
			batch.lines[n++] = steady[3 * (k - 1) + 1];
			batch.lines[n++] = steady[3 * k];
			batch.lines[n++] = steady[3 * k + 1];
			batch.lines[n++] = 2f * steady[3 * k + 2];
		}
		batch.length = n;
		batch.page = new Path();
		batch.page.moveTo((float) style[PAGE], (float) style[PAGE + 1]);
		for (int c = 1; c < 4; c++) {
			batch.page.lineTo((float) style[PAGE + 2 * c], (float) style[PAGE + 2 * c + 1]);
		}
		batch.page.close();
		if (n > 0) {
			front.renderFrontBufferedLayer(batch);
		}
	}

	@RequiresApi(29)
	@SuppressWarnings("unchecked")
	private static CanvasFrontBufferedRenderer<Batch> front() {
		if (renderer == null) {
			try {
				renderer = new CanvasFrontBufferedRenderer<>(surface, new Painter());
				Log.i(TAG, "front buffer renderer created");
			} catch (RuntimeException e) {
				Log.e(TAG, "no front buffer renderer", e);
				surface = null;
				return null;
			}
		}
		return (CanvasFrontBufferedRenderer<Batch>) renderer;
	}

	@SuppressWarnings("unchecked")
	private static void clear() {
		if (Build.VERSION.SDK_INT >= 29 && renderer != null) {
			CanvasFrontBufferedRenderer<Batch> front = (CanvasFrontBufferedRenderer<Batch>) renderer;
			if (front.isValid()) {
				front.clear();
			}
		}
	}

	private static final class Batch {
		int color;
		float[] lines;  // x0, y0, x1, y1, width per segment
		int length;  // how much of lines is filled
		Path page;
	}

	@RequiresApi(29)
	private static final class Painter implements CanvasFrontBufferedRenderer.Callback<Batch> {
		private final Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);

		Painter() {
			paint.setStrokeCap(Paint.Cap.ROUND);
		}

		private void lay(Canvas canvas, Batch batch) {
			canvas.save();
			canvas.clipPath(batch.page);
			paint.setColor(batch.color);
			for (int i = 0; i + 4 < batch.length; i += 5) {
				paint.setStrokeWidth(batch.lines[i + 4]);
				canvas.drawLine(batch.lines[i], batch.lines[i + 1], batch.lines[i + 2], batch.lines[i + 3], paint);
			}
			canvas.restore();
		}

		@Override
		public void onDrawFrontBufferedLayer(@NonNull Canvas canvas, int width, int height, Batch batch) {
			canvas.drawColor(Color.TRANSPARENT, PorterDuff.Mode.CLEAR);  // the tail moved on: what it left, Godot shows
			lay(canvas, batch);
		}

		@Override
		public void onDrawMultiBufferedLayer(@NonNull Canvas canvas, int width, int height,
				@NonNull Collection<? extends Batch> batches) {
			canvas.drawColor(Color.TRANSPARENT, PorterDuff.Mode.CLEAR);  // never committed: Godot draws the finished ink
		}
	}
}
