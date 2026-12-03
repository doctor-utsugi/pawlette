package com.godot.game;

import android.graphics.Bitmap;
import android.media.MediaMetadataRetriever;
import android.util.Log;

import java.io.ByteArrayOutputStream;

/**
 * Frames out of a video file, for rotoscoping (CSP's movie import): open() says how long it
 * runs, frame() gives the picture at a time as a JPEG no larger than asked, close() lets the
 * file go. Called from GDScript through JavaClassWrapper.
 */
public final class VideoTool {
	private static final String TAG = "DigiCanvaVideo";
	private static MediaMetadataRetriever retriever;

	private VideoTool() {}

	/** The video's length in milliseconds, or -1 when it cannot be read. */
	public static synchronized long open(String path) {
		close();
		try {
			retriever = new MediaMetadataRetriever();
			retriever.setDataSource(path);
			String ms = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION);
			return ms == null ? -1 : Long.parseLong(ms);
		} catch (Exception e) {
			Log.e(TAG, "open " + path, e);
			close();
			return -1;
		}
	}

	/** The frame nearest `ms`, its longer side at most `maxSide` px, as JPEG; empty if none. */
	public static synchronized byte[] frame(long ms, int maxSide) {
		if (retriever == null) {
			return new byte[0];
		}
		try {
			Bitmap b = retriever.getFrameAtTime(ms * 1000L, MediaMetadataRetriever.OPTION_CLOSEST);
			if (b == null) {
				return new byte[0];
			}
			int w = b.getWidth(), h = b.getHeight();
			float k = Math.min(1f, maxSide / (float) Math.max(w, h));
			if (k < 1f) {
				Bitmap small = Bitmap.createScaledBitmap(b, Math.max(1, Math.round(w * k)), Math.max(1, Math.round(h * k)), true);
				b.recycle();
				b = small;
			}
			ByteArrayOutputStream out = new ByteArrayOutputStream();
			b.compress(Bitmap.CompressFormat.JPEG, 92, out);
			b.recycle();
			return out.toByteArray();
		} catch (Exception e) {
			Log.e(TAG, "frame " + ms, e);
			return new byte[0];
		}
	}

	public static synchronized void close() {
		if (retriever != null) {
			try {
				retriever.release();
			} catch (Exception ignored) {
			}
			retriever = null;
		}
	}
}
