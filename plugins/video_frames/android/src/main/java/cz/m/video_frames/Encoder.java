package cz.m.video_frames;

import android.media.Image;
import android.media.MediaCodec;
import android.media.MediaCodecInfo;
import android.media.MediaCodecList;
import android.media.MediaFormat;
import android.media.MediaMuxer;
import android.os.SystemClock;

import java.io.File;
import java.io.IOException;
import java.nio.ByteBuffer;
import java.util.ArrayList;
import java.util.List;

/**
 * Ukladani MP4 (H.264, BT.709) pres MediaCodec. Snimek se zapisuje do Image, ktery sam rika,
 * jak ma cip (Tensor, Snapdragon, MediaTek...) usporadane radky, takze se obraz nezkosi ani nezezelena.
 */
class Encoder {
    private static final String MIME = MediaFormat.MIMETYPE_VIDEO_AVC;

    private final String path;
    private final int w;
    private final int h;
    private final int fps;
    private final MediaCodec codec;
    private final MediaMuxer muxer;
    private final MediaCodec.BufferInfo info = new MediaCodec.BufferInfo();
    private int track = -1;
    private int count;
    private boolean ended;

    Encoder(String path, int w, int h, int fps, int bitrate) throws IOException {
        this.path = path;
        this.w = w;
        this.h = h;
        this.fps = Math.max(1, fps);
        codec = open(w, h, this.fps, bitrate);
        try {
            muxer = new MediaMuxer(path, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4);
        } catch (IOException | RuntimeException e) {
            codec.release();
            throw e;
        }
    }

    /** Hlavni enkoder telefonu, a kdyz rozmer nebo nastaveni odmitne, zkusi dalsi (i softwarovy). */
    private static MediaCodec open(int w, int h, int fps, int bitrate) throws IOException {
        List<String> names = new ArrayList<>();
        names.add(null);
        for (MediaCodecInfo i : new MediaCodecList(MediaCodecList.REGULAR_CODECS).getCodecInfos()) {
            if (!i.isEncoder()) continue;
            for (String t : i.getSupportedTypes()) if (t.equalsIgnoreCase(MIME)) names.add(i.getName());
        }
        Exception last = null;
        for (String name : names) {
            MediaCodec c = null;
            try {
                c = name == null ? MediaCodec.createEncoderByType(MIME) : MediaCodec.createByCodecName(name);
                MediaCodecInfo.VideoCapabilities v = c.getCodecInfo().getCapabilitiesForType(MIME).getVideoCapabilities();
                MediaFormat f = MediaFormat.createVideoFormat(MIME, w, h);
                f.setInteger(MediaFormat.KEY_COLOR_FORMAT, MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420Flexible);
                f.setInteger(MediaFormat.KEY_BIT_RATE, v == null ? bitrate : v.getBitrateRange().clamp(bitrate));
                f.setInteger(MediaFormat.KEY_FRAME_RATE, fps);
                f.setInteger(MediaFormat.KEY_I_FRAME_INTERVAL, 1);
                f.setInteger(MediaFormat.KEY_COLOR_STANDARD, MediaFormat.COLOR_STANDARD_BT709);
                f.setInteger(MediaFormat.KEY_COLOR_RANGE, MediaFormat.COLOR_RANGE_LIMITED);
                f.setInteger(MediaFormat.KEY_COLOR_TRANSFER, MediaFormat.COLOR_TRANSFER_SDR_VIDEO);
                c.configure(f, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE);
                c.start();
                return c;
            } catch (Exception e) {
                android.util.Log.w("MLAB", "enkoder " + name + ": " + e);
                last = e;
                if (c != null) c.release();
            }
        }
        throw new IOException("MP4 se nepodařilo vytvořit", last);
    }

    void frame(byte[] rgba) throws IOException {
        if (rgba.length < w * h * 4) throw new IOException("Snímek se nepodařilo uložit do MP4");
        int in = input();
        ByteBuffer raw = codec.getInputBuffer(in);
        int size = raw == null ? w * h * 3 / 2 : raw.capacity();
        Image img = codec.getInputImage(in);
        if (img == null) throw new IOException("Snímek se nepodařilo uložit do MP4");
        fill(img.getPlanes(), rgba);
        codec.queueInputBuffer(in, 0, size, count * 1000000L / fps, 0);
        count++;
        drain(0);
    }

    private int input() throws IOException {
        long limit = SystemClock.elapsedRealtime() + 10000;
        while (true) {
            int in = codec.dequeueInputBuffer(5000);
            if (in >= 0) return in;
            drain(0);
            if (SystemClock.elapsedRealtime() > limit) throw new IOException("Snímek se nepodařilo uložit do MP4");
        }
    }

    private void fill(Image.Plane[] p, byte[] s) {
        ByteBuffer yb = p[0].getBuffer(), ub = p[1].getBuffer(), vb = p[2].getBuffer();
        int yr = p[0].getRowStride(), ur = p[1].getRowStride(), vr = p[2].getRowStride();
        int yp = p[0].getPixelStride(), up = p[1].getPixelStride(), vp = p[2].getPixelStride();
        byte[] row = new byte[w];
        for (int y = 0; y < h; y++) {
            int o = y * w * 4;
            for (int x = 0; x < w; x++, o += 4) {
                int r = s[o] & 255, g = s[o + 1] & 255, b = s[o + 2] & 255;
                row[x] = (byte) (16 + ((11966 * r + 40254 * g + 4064 * b + 32768) >> 16));
            }
            if (yp == 1) {
                yb.position(y * yr);
                yb.put(row, 0, w);
            } else {
                for (int x = 0; x < w; x++) yb.put(y * yr + x * yp, row[x]);
            }
        }
        for (int y = 0; y < h / 2; y++) {
            int o = y * 2 * w * 4, q = o + w * 4;
            for (int x = 0; x < w / 2; x++, o += 8, q += 8) {
                int r = (s[o] & 255) + (s[o + 4] & 255) + (s[q] & 255) + (s[q + 4] & 255);
                int g = (s[o + 1] & 255) + (s[o + 5] & 255) + (s[q + 1] & 255) + (s[q + 5] & 255);
                int b = (s[o + 2] & 255) + (s[o + 6] & 255) + (s[q + 2] & 255) + (s[q + 6] & 255);
                ub.put(y * ur + x * up, (byte) (128 + ((-6596 * r - 22189 * g + 28784 * b + 131072) >> 18)));
                vb.put(y * vr + x * vp, (byte) (128 + ((28784 * r - 26145 * g - 2639 * b + 131072) >> 18)));
            }
        }
    }

    /** Hotova data do souboru. S wait > 0 ceka az na konec proudu. */
    private void drain(long wait) throws IOException {
        long limit = SystemClock.elapsedRealtime() + wait;
        while (!ended) {
            int out = codec.dequeueOutputBuffer(info, wait > 0 ? 10000 : 0);
            if (out == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                if (track < 0) {
                    track = muxer.addTrack(codec.getOutputFormat());
                    muxer.start();
                }
            } else if (out >= 0) {
                ByteBuffer b = codec.getOutputBuffer(out);
                boolean config = (info.flags & MediaCodec.BUFFER_FLAG_CODEC_CONFIG) != 0;
                if (b != null && info.size > 0 && !config && track >= 0) {
                    b.position(info.offset);
                    b.limit(info.offset + info.size);
                    muxer.writeSampleData(track, b, info);
                }
                if ((info.flags & MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) ended = true;
                codec.releaseOutputBuffer(out, false);
            } else if (out == MediaCodec.INFO_TRY_AGAIN_LATER) {
                if (wait == 0) return;
                if (SystemClock.elapsedRealtime() > limit) throw new IOException("MP4 se nepodařilo uložit");
            }
        }
    }

    void finish() throws IOException {
        try {
            int in = input();
            codec.queueInputBuffer(in, 0, 0, count * 1000000L / fps, MediaCodec.BUFFER_FLAG_END_OF_STREAM);
            drain(15000);
            if (track < 0) throw new IOException("MP4 se nepodařilo uložit");
            muxer.stop();
        } finally {
            release();
        }
    }

    /** Zruseni nebo chyba: uvolni enkoder a smaze nedokonceny soubor. */
    void cancel() {
        release();
        //noinspection ResultOfMethodCallIgnored
        new File(path).delete();
    }

    private void release() {
        try {
            codec.stop();
        } catch (RuntimeException ignored) {
        }
        codec.release();
        try {
            muxer.release();
        } catch (RuntimeException ignored) {
        }
    }
}
