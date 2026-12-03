package com.godot.game;

import android.media.Image;
import android.media.MediaCodec;
import android.media.MediaCodecInfo;
import android.media.MediaFormat;
import android.media.MediaMuxer;
import android.util.Log;

import java.nio.ByteBuffer;
import java.util.ArrayList;

/**
 * An animation as an H.264 MP4, frame by frame: start(), audio() if it has
 * a sound track, a frame() for each picture (RGBA, the size given to
 * start), finish(). The pictures go to the encoder through its input Image,
 * whose planes may have any row and pixel stride: the portable way to feed
 * MediaCodec's YUV. The sound (16-bit PCM) is encoded to AAC alongside,
 * always up to the time of the frame just given, so the two keep together;
 * it is cut where the animation ends. Called from GDScript through
 * JavaClassWrapper, one export at a time.
 */
public final class Mp4Writer {
	private static final String TAG = "DigiCanvaMp4";
	private static final long TIMEOUT_US = 10000;

	private static MediaCodec codec, audioCodec;
	private static MediaMuxer muxer;
	private static int track = -1, audioTrack = -1;
	private static boolean muxing;
	private static int width, height, fps, frames;
	private static byte[] pcm;
	private static int pcmPos, bytesPerSecond;
	private static boolean audioEnded;
	private static final MediaCodec.BufferInfo info = new MediaCodec.BufferInfo();
	private static final MediaCodec.BufferInfo audioInfo = new MediaCodec.BufferInfo();
	// Encoded samples that came before both tracks were known (the muxer starts then).
	private static final ArrayList<Object[]> waiting = new ArrayList<>();

	private Mp4Writer() {}

	/** Opens the encoder and the file. False if this device cannot. */
	public static synchronized boolean start(String path, int w, int h, int framesPerSecond, int bitrate) {
		try {
			release();
			width = w;
			height = h;
			fps = framesPerSecond;
			frames = 0;
			MediaFormat format = MediaFormat.createVideoFormat(MediaFormat.MIMETYPE_VIDEO_AVC, w, h);
			format.setInteger(MediaFormat.KEY_COLOR_FORMAT, MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420Flexible);
			format.setInteger(MediaFormat.KEY_BIT_RATE, bitrate);
			format.setInteger(MediaFormat.KEY_FRAME_RATE, framesPerSecond);
			format.setInteger(MediaFormat.KEY_I_FRAME_INTERVAL, 1);
			codec = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_VIDEO_AVC);
			codec.configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE);
			codec.start();
			muxer = new MediaMuxer(path, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4);
			return true;
		} catch (Exception e) {
			Log.e(TAG, "start", e);
			release();
			return false;
		}
	}

	/** The sound track, 16-bit little-endian PCM: given before the first frame. */
	public static synchronized boolean audio(byte[] samples, int rate, int channels) {
		if (codec == null || frames > 0 || samples.length == 0) {
			return false;
		}
		try {
			MediaFormat format = MediaFormat.createAudioFormat(MediaFormat.MIMETYPE_AUDIO_AAC, rate, channels);
			format.setInteger(MediaFormat.KEY_AAC_PROFILE, MediaCodecInfo.CodecProfileLevel.AACObjectLC);
			format.setInteger(MediaFormat.KEY_BIT_RATE, 128000);
			format.setInteger(MediaFormat.KEY_MAX_INPUT_SIZE, 16384);
			audioCodec = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_AUDIO_AAC);
			audioCodec.configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE);
			audioCodec.start();
			pcm = samples;
			pcmPos = 0;
			bytesPerSecond = rate * channels * 2;
			audioEnded = false;
			return true;
		} catch (Exception e) {
			Log.e(TAG, "audio", e);
			audioCodec = null;
			pcm = null;
			return false;
		}
	}

	/** One picture, RGBA rows top to bottom. False if it could not go in. */
	public static synchronized boolean frame(byte[] rgba) {
		if (codec == null || rgba.length < width * height * 4) {
			return false;
		}
		try {
			int index = -1;
			for (int tries = 0; tries < 200 && index < 0; tries++) {
				index = codec.dequeueInputBuffer(TIMEOUT_US);
				if (index < 0) {
					drain(false);
				}
			}
			if (index < 0) {
				return false;
			}
			Image image = codec.getInputImage(index);
			fill(image, rgba);
			long pts = (long) frames * 1000000L / fps;
			codec.queueInputBuffer(index, 0, width * height * 3 / 2, pts, 0);
			frames++;
			feedAudio((long) frames * 1000000L / fps, false);  // the sound up to the end of this frame
			drain(false);
			drainAudio(false);
			return true;
		} catch (Exception e) {
			Log.e(TAG, "frame", e);
			return false;
		}
	}

	/** Ends the streams and closes the file. False if it did not come out. */
	public static synchronized boolean finish() {
		if (codec == null) {
			return false;
		}
		boolean ok = false;
		try {
			int index = -1;
			for (int tries = 0; tries < 200 && index < 0; tries++) {
				index = codec.dequeueInputBuffer(TIMEOUT_US);
				if (index < 0) {
					drain(false);
				}
			}
			if (index >= 0) {
				long pts = (long) frames * 1000000L / fps;
				codec.queueInputBuffer(index, 0, 0, pts, MediaCodec.BUFFER_FLAG_END_OF_STREAM);
			}
			feedAudio((long) frames * 1000000L / fps, true);  // cut where the animation ends
			drain(true);
			drainAudio(true);
			ok = muxing;
		} catch (Exception e) {
			Log.e(TAG, "finish", e);
		}
		release();
		return ok;
	}

	public static synchronized int frames() {
		return frames;
	}

	/** PCM into the audio encoder up to `untilUs` (and its end of stream with `end`). */
	private static void feedAudio(long untilUs, boolean end) {
		if (audioCodec == null || audioEnded) {
			return;
		}
		long untilByte = Math.min(pcm.length, untilUs * bytesPerSecond / 1000000L) & ~3L;
		for (int guard = 0; guard < 100000; guard++) {
			boolean more = pcmPos < untilByte;
			if (!more && !end) {
				return;
			}
			int in = audioCodec.dequeueInputBuffer(TIMEOUT_US);
			if (in < 0) {
				drainAudio(false);
				continue;
			}
			long pts = (long) pcmPos * 1000000L / bytesPerSecond;
			if (!more) {
				audioCodec.queueInputBuffer(in, 0, 0, pts, MediaCodec.BUFFER_FLAG_END_OF_STREAM);
				audioEnded = true;
				return;
			}
			ByteBuffer buf = audioCodec.getInputBuffer(in);
			buf.clear();
			int n = (int) Math.min(buf.remaining(), untilByte - pcmPos) & ~3;
			buf.put(pcm, pcmPos, n);
			audioCodec.queueInputBuffer(in, 0, n, pts, 0);
			pcmPos += n;
		}
	}

	private static void maybeStartMuxer() {
		if (muxing || track < 0 || (audioCodec != null && audioTrack < 0)) {
			return;
		}
		muxer.start();
		muxing = true;
		for (Object[] w : waiting) {
			muxer.writeSampleData((Integer) w[0], (ByteBuffer) w[1], (MediaCodec.BufferInfo) w[2]);
		}
		waiting.clear();
	}

	private static void write(int t, ByteBuffer data, MediaCodec.BufferInfo bi) {
		if (muxing) {
			muxer.writeSampleData(t, data, bi);
			return;
		}
		ByteBuffer copy = ByteBuffer.allocate(bi.size);
		copy.put(data);
		copy.flip();
		MediaCodec.BufferInfo kept = new MediaCodec.BufferInfo();
		kept.set(0, bi.size, bi.presentationTimeUs, bi.flags);
		waiting.add(new Object[] {t, copy, kept});
	}

	/** What the video encoder has made, into the file; to the end of the stream if `end`. */
	private static void drain(boolean end) {
		for (int idle = 0; idle < (end ? 500 : 2); ) {
			int out = codec.dequeueOutputBuffer(info, TIMEOUT_US);
			if (out == MediaCodec.INFO_TRY_AGAIN_LATER) {
				idle++;
				if (end) {
					drainAudio(false);
				}
				continue;
			}
			if (out == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
				track = muxer.addTrack(codec.getOutputFormat());
				maybeStartMuxer();
				continue;
			}
			if (out < 0) {
				continue;
			}
			ByteBuffer data = codec.getOutputBuffer(out);
			if ((info.flags & MediaCodec.BUFFER_FLAG_CODEC_CONFIG) != 0) {
				info.size = 0;  // the codec's own setup: the muxer has it from the format
			}
			if (info.size > 0 && data != null) {
				data.position(info.offset);
				data.limit(info.offset + info.size);
				write(track, data, info);
			}
			codec.releaseOutputBuffer(out, false);
			if ((info.flags & MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) {
				return;
			}
		}
	}

	private static void drainAudio(boolean end) {
		if (audioCodec == null) {
			return;
		}
		for (int idle = 0; idle < (end ? 500 : 2); ) {
			int out = audioCodec.dequeueOutputBuffer(audioInfo, TIMEOUT_US);
			if (out == MediaCodec.INFO_TRY_AGAIN_LATER) {
				idle++;
				continue;
			}
			if (out == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
				audioTrack = muxer.addTrack(audioCodec.getOutputFormat());
				maybeStartMuxer();
				continue;
			}
			if (out < 0) {
				continue;
			}
			ByteBuffer data = audioCodec.getOutputBuffer(out);
			if ((audioInfo.flags & MediaCodec.BUFFER_FLAG_CODEC_CONFIG) != 0) {
				audioInfo.size = 0;
			}
			if (audioInfo.size > 0 && data != null) {
				data.position(audioInfo.offset);
				data.limit(audioInfo.offset + audioInfo.size);
				write(audioTrack, data, audioInfo);
			}
			audioCodec.releaseOutputBuffer(out, false);
			if ((audioInfo.flags & MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) {
				return;
			}
		}
	}

	/** RGBA into the image's Y, U and V planes (BT.601, limited range), as its strides say. */
	private static void fill(Image image, byte[] rgba) {
		Image.Plane[] planes = image.getPlanes();
		ByteBuffer y = planes[0].getBuffer();
		ByteBuffer u = planes[1].getBuffer();
		ByteBuffer v = planes[2].getBuffer();
		int yRow = planes[0].getRowStride(), yPix = planes[0].getPixelStride();
		int uRow = planes[1].getRowStride(), uPix = planes[1].getPixelStride();
		int vRow = planes[2].getRowStride(), vPix = planes[2].getPixelStride();
		for (int row = 0; row < height; row++) {
			int src = row * width * 4;
			int dst = row * yRow;
			for (int col = 0; col < width; col++) {
				int r = rgba[src] & 0xff, g = rgba[src + 1] & 0xff, b = rgba[src + 2] & 0xff;
				y.put(dst, (byte) (((66 * r + 129 * g + 25 * b + 128) >> 8) + 16));
				src += 4;
				dst += yPix;
			}
		}
		for (int row = 0; row < height / 2; row++) {
			for (int col = 0; col < width / 2; col++) {
				int src = (row * 2 * width + col * 2) * 4;
				int r = rgba[src] & 0xff, g = rgba[src + 1] & 0xff, b = rgba[src + 2] & 0xff;
				u.put(row * uRow + col * uPix, (byte) (((-38 * r - 74 * g + 112 * b + 128) >> 8) + 128));
				v.put(row * vRow + col * vPix, (byte) (((112 * r - 94 * g - 18 * b + 128) >> 8) + 128));
			}
		}
	}

	private static void release() {
		for (MediaCodec c : new MediaCodec[] {codec, audioCodec}) {
			try {
				if (c != null) {
					c.stop();
					c.release();
				}
			} catch (Exception ignored) {
			}
		}
		try {
			if (muxer != null) {
				if (muxing) {
					muxer.stop();
				}
				muxer.release();
			}
		} catch (Exception ignored) {
		}
		codec = null;
		audioCodec = null;
		muxer = null;
		muxing = false;
		track = -1;
		audioTrack = -1;
		pcm = null;
		waiting.clear();
	}
}
