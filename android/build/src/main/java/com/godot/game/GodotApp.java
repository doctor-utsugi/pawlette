/**************************************************************************/
/*  GodotApp.java                                                         */
/**************************************************************************/
/*                         This file is part of:                          */
/*                             GODOT ENGINE                               */
/*                        https://godotengine.org                         */
/**************************************************************************/
/* Copyright (c) 2014-present Godot Engine contributors (see AUTHORS.md). */
/* Copyright (c) 2007-2014 Juan Linietsky, Ariel Manzur.                  */
/*                                                                        */
/* Permission is hereby granted, free of charge, to any person obtaining  */
/* a copy of this software and associated documentation files (the        */
/* "Software"), to deal in the Software without restriction, including    */
/* without limitation the rights to use, copy, modify, merge, publish,    */
/* distribute, sublicense, and/or sell copies of the Software, and to     */
/* permit persons to whom the Software is furnished to do so, subject to  */
/* the following conditions:                                              */
/*                                                                        */
/* The above copyright notice and this permission notice shall be         */
/* included in all copies or substantial portions of the Software.        */
/*                                                                        */
/* THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND,        */
/* EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF     */
/* MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. */
/* IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY   */
/* CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT,   */
/* TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE      */
/* SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.                 */
/**************************************************************************/

package com.godot.game;

import org.godotengine.godot.Godot;
import org.godotengine.godot.GodotActivity;

import android.os.Bundle;
import android.util.Log;
import android.content.IntentFilter;
import android.view.MotionEvent;
import android.view.SurfaceView;
import android.view.View;
import android.view.ViewGroup;

import androidx.core.content.ContextCompat;
import androidx.fragment.app.Fragment;
import androidx.fragment.app.FragmentManager;

import androidx.input.motionprediction.MotionEventPredictor;

import androidx.activity.EdgeToEdge;
import androidx.core.splashscreen.SplashScreen;

/**
 * Template activity for Godot Android builds.
 * Feel free to extend and modify this class for your custom logic.
 */
public class GodotApp extends GodotActivity {
	private MotionEventPredictor predictor;
	static GodotApp current;  // for tools that need the activity (PrintTool)

	static {
		// .NET libraries.
		if (BuildConfig.FLAVOR.equals("mono")) {
			try {
				Log.v("GODOT", "Loading System.Security.Cryptography.Native.Android library");
				System.loadLibrary("System.Security.Cryptography.Native.Android");
			} catch (UnsatisfiedLinkError e) {
				Log.e("GODOT", "Unable to load System.Security.Cryptography.Native.Android library");
			}
		}
	}

	private final Runnable updateWindowAppearance = () -> {
		Godot godot = getGodot();
		if (godot != null) {
			godot.enableImmersiveMode(godot.isInImmersiveMode(), true);
			godot.enableEdgeToEdge(godot.isInEdgeToEdgeMode(), true);
			godot.setSystemBarsAppearance();
		}
	};

	@Override
	public void onCreate(Bundle savedInstanceState) {
		SplashScreen splashScreen = SplashScreen.installSplashScreen(this);
		EdgeToEdge.enable(this);
		// The engine's surface goes over the window, not under it: once the on-screen keyboard
		// had closed, the window was composited over the picture with a faint black (12%) and the
		// whole app showed darker until it restarted. The window holds only Godot's hidden text
		// field, so nothing is lost; it has to be set before the view is attached.
		getSupportFragmentManager().registerFragmentLifecycleCallbacks(new FragmentManager.FragmentLifecycleCallbacks() {
			@Override
			public void onFragmentViewCreated(FragmentManager fm, Fragment f, View v, Bundle state) {
				SurfaceView surface = findSurface(v);
				if (surface != null) {
					surface.setZOrderOnTop(true);
					PenOverlay.attach(surface);
				}
			}
		}, true);
		super.onCreate(savedInstanceState);
		current = this;
		predictor = MotionEventPredictor.newInstance(getWindow().getDecorView());
		if (BuildConfig.DEBUG) {
			ContextCompat.registerReceiver(this, new GestureInjector(getWindow().getDecorView()),
					new IntentFilter(GestureInjector.ACTION), ContextCompat.RECEIVER_EXPORTED);
		}

		Godot godot = getGodot();
		if (godot != null && godot.getDisableGodotSplash()) {
			splashScreen.setKeepOnScreenCondition(() -> godot.getRunStatus() != Godot.RunStatus.STARTED);
		}
	}

	private static SurfaceView findSurface(View v) {
		if (v instanceof SurfaceView) {
			return (SurfaceView) v;
		}
		if (v instanceof ViewGroup) {
			ViewGroup g = (ViewGroup) v;
			for (int i = 0; i < g.getChildCount(); i++) {
				SurfaceView found = findSurface(g.getChildAt(i));
				if (found != null) {
					return found;
				}
			}
		}
		return null;
	}

	@Override
	public void onResume() {
		super.onResume();
		updateWindowAppearance.run();
	}

	@Override
	public void onGodotMainLoopStarted() {
		super.onGodotMainLoopStarted();
		runOnUiThread(updateWindowAppearance);
	}

	@Override
	public void onGodotForceQuit(Godot instance) {
		if (!BuildConfig.FLAVOR.equals("instrumented")) {
			// For instrumented builds, we disable force-quitting to allow the instrumented tests to complete
			// successfully, otherwise they fail when the process crashes.
			super.onGodotForceQuit(instance);
		}
	}

	/**
	 * Stylus and finger events go to PenChannel first, whole: Godot reads only the newest
	 * sample of each MotionEvent and no timestamps, so the canvas takes the pen
	 * from the channel and Godot gets the event as before, for its UI. Pen-down
	 * asks for unbuffered dispatch, so samples arrive as the pen reports them
	 * rather than batched to the next frame, and every event also feeds the
	 * system's motion predictor.
	 */
	@Override
	public boolean dispatchTouchEvent(MotionEvent event) {
		if (isPen(event)) {
			if (event.getActionMasked() == MotionEvent.ACTION_DOWN) {
				getWindow().getDecorView().requestUnbufferedDispatch(event);
			}
			PenChannel.record(event);
			PenOverlay.record(event);
			if (predictor != null) {
				predictor.record(event);
				PenChannel.setPrediction(predictor.predict());
			}
		} else if (event.getPointerCount() > 0 && event.getToolType(0) == MotionEvent.TOOL_TYPE_FINGER) {
			PenChannel.recordFingers(event);
		}
		return super.dispatchTouchEvent(event);
	}

	/**
	 * The side button pressed while the pen hovers arrives as a generic motion
	 * event, not a touch; Krita opens its popup palette on it, and so do we.
	 */
	@Override
	public boolean dispatchGenericMotionEvent(MotionEvent event) {
		traceButtons(event);
		// Either of the pen's two buttons (some pens send the mouse's secondary
		// and tertiary buttons for them instead).
		int sides = MotionEvent.BUTTON_STYLUS_PRIMARY | MotionEvent.BUTTON_STYLUS_SECONDARY
				| MotionEvent.BUTTON_SECONDARY | MotionEvent.BUTTON_TERTIARY;
		if (isPen(event) && event.getActionMasked() == MotionEvent.ACTION_BUTTON_PRESS
				&& (event.getButtonState() & sides) != 0) {
			PenChannel.recordButton(event);
			return true;
		}
		if (isPen(event)) {
			switch (event.getActionMasked()) {
				case MotionEvent.ACTION_HOVER_ENTER:
				case MotionEvent.ACTION_HOVER_MOVE:
				case MotionEvent.ACTION_HOVER_EXIT:
					PenChannel.recordHover(event);  // and on to Godot, for its UI
					break;
				default:
					break;
			}
		}
		return super.dispatchGenericMotionEvent(event);
	}

	private static int tracedButtons;

	/** Logs each change of the buttons seen off the screen: which events a pen's buttons send differs by tablet. */
	private static void traceButtons(MotionEvent event) {
		int state = event.getButtonState();
		int action = event.getActionMasked();
		if (state != tracedButtons || action == MotionEvent.ACTION_BUTTON_PRESS || action == MotionEvent.ACTION_BUTTON_RELEASE) {
			tracedButtons = state;
			android.util.Log.i("godot", "PENGENERIC action=" + action + " state=" + state + " source=" + event.getSource()
					+ " tool=" + (event.getPointerCount() > 0 ? event.getToolType(0) : -1));
		}
	}

	private static boolean isPen(MotionEvent event) {
		if (event.getPointerCount() == 0) {
			return false;
		}
		int tool = event.getToolType(0);
		return tool == MotionEvent.TOOL_TYPE_STYLUS || tool == MotionEvent.TOOL_TYPE_ERASER;
	}

	@Override
	protected boolean isPiPEnabled() {
		return true;
	}
}
