package com.godot.game;

import android.media.MediaCodec;
import android.media.MediaExtractor;
import android.media.MediaFormat;
import android.util.Log;

import java.io.ByteArrayOutputStream;
import java.nio.ByteBuffer;

/**
 * A sound file (mp3, m4a, ogg, wav: whatever the device decodes) as 16-bit
 * PCM, for the animation timeline: decode() leaves the samples, rate() and
 * channels() say how to read them. Called from GDScript through
 * JavaClassWrapper.
 */
public final class AudioTool {
	private static final String TAG = "DigiCanvaAudio";
	private static int rate = 0, channels = 0;

	private AudioTool() {}

	public static synchronized int rate() { return rate; }

	public static synchronized int channels() { return channels; }

	/** The file's first audio track as interleaved 16-bit little-endian PCM; empty if it cannot. */
	public static synchronized byte[] decode(String path) {
		MediaExtractor extractor = new MediaExtractor();
		MediaCodec codec = null;
		ByteArrayOutputStream out = new ByteArrayOutputStream();
		try {
			extractor.setDataSource(path);
			int track = -1;
			MediaFormat format = null;
			for (int i = 0; i < extractor.getTrackCount(); i++) {
				MediaFormat f = extractor.getTrackFormat(i);
				String mime = f.getString(MediaFormat.KEY_MIME);
				if (mime != null && mime.startsWith("audio/")) {
					track = i;
					format = f;
					break;
				}
			}
			if (track < 0) {
				return new byte[0];
			}
			extractor.selectTrack(track);
			rate = format.getInteger(MediaFormat.KEY_SAMPLE_RATE);
			channels = format.getInteger(MediaFormat.KEY_CHANNEL_COUNT);
			codec = MediaCodec.createDecoderByType(format.getString(MediaFormat.KEY_MIME));
			codec.configure(format, null, null, 0);
			codec.start();
			MediaCodec.BufferInfo info = new MediaCodec.BufferInfo();
			boolean inputDone = false;
			for (int guard = 0; guard < 2000000; guard++) {
				if (!inputDone) {
					int in = codec.dequeueInputBuffer(10000);
					if (in >= 0) {
						ByteBuffer buf = codec.getInputBuffer(in);
						int size = extractor.readSampleData(buf, 0);
						if (size < 0) {
							codec.queueInputBuffer(in, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM);
							inputDone = true;
						} else {
							codec.queueInputBuffer(in, 0, size, extractor.getSampleTime(), 0);
							extractor.advance();
						}
					}
				}
				int o = codec.dequeueOutputBuffer(info, 10000);
				if (o == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
					MediaFormat of = codec.getOutputFormat();
					rate = of.getInteger(MediaFormat.KEY_SAMPLE_RATE);
					channels = of.getInteger(MediaFormat.KEY_CHANNEL_COUNT);
				} else if (o >= 0) {
					ByteBuffer data = codec.getOutputBuffer(o);
					if (data != null && info.size > 0) {
						byte[] chunk = new byte[info.size];
						data.position(info.offset);
						data.get(chunk, 0, info.size);
						out.write(chunk, 0, chunk.length);
					}
					codec.releaseOutputBuffer(o, false);
					if ((info.flags & MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) {
						break;
					}
				}
			}
		} catch (Exception e) {
			Log.e(TAG, "decode", e);
			return new byte[0];
		} finally {
			try {
				if (codec != null) {
					codec.stop();
					codec.release();
				}
			} catch (Exception ignored) {
			}
			extractor.release();
		}
		return out.toByteArray();
	}
}
