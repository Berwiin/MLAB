package cz.m.video_frames;

import android.graphics.Rect;
import android.media.Image;
import android.media.MediaCodec;
import android.media.MediaCodecInfo;
import android.media.MediaExtractor;
import android.media.MediaFormat;
import android.os.Build;
import android.os.SystemClock;

import java.io.IOException;
import java.nio.ByteBuffer;

/**
 * Plynule dekodovani pres MediaCodec: jdouci snimky za sebou neotviraji dekoder znovu,
 * takze prehravani a export jsou mnohem rychlejsi nez MediaMetadataRetriever.
 */
class Decoder {
    private static final int P010 = 54;

    private final MediaExtractor extractor = new MediaExtractor();
    private final MediaCodec codec;
    private final MediaCodec.BufferInfo info = new MediaCodec.BufferInfo();
    final int width;
    final int height;
    final int rotation;
    /** HDR video, ktere telefon neumi rovnou prevest na bezny jas. */
    boolean hdr;
    private boolean known; // vystupni format uz dekoder oznamil

    private int cur = -1;
    private long curUs = -1;
    private int next = -1;
    private long nextUs = -1;
    private boolean inputDone;
    private boolean outputDone;
    private boolean bt601;
    private boolean full;

    Decoder(String path, int rot) throws IOException {
        MediaFormat f = null;
        MediaCodec c = null;
        try {
            extractor.setDataSource(path);
            for (int i = 0; i < extractor.getTrackCount(); i++) {
                MediaFormat t = extractor.getTrackFormat(i);
                String mime = t.getString(MediaFormat.KEY_MIME);
                if (mime != null && mime.startsWith("video/")) {
                    extractor.selectTrack(i);
                    f = t;
                    break;
                }
            }
            if (f == null) throw new IOException("Video nemá obrazovou stopu nebo ho systém neumí přehrát");
            width = f.getInteger(MediaFormat.KEY_WIDTH);
            height = f.getInteger(MediaFormat.KEY_HEIGHT);
            rotation = rot; // stejne otoceni, z jakeho se pocitaji rozmery
            int transfer = get(f, MediaFormat.KEY_COLOR_TRANSFER, 0);
            hdr = transfer == MediaFormat.COLOR_TRANSFER_HLG || transfer == MediaFormat.COLOR_TRANSFER_ST2084;
            readColor(f);
            f.setInteger(MediaFormat.KEY_COLOR_FORMAT, MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420Flexible);
            if (hdr && Build.VERSION.SDK_INT >= 31) {
                f.setInteger(MediaFormat.KEY_COLOR_TRANSFER_REQUEST, MediaFormat.COLOR_TRANSFER_SDR_VIDEO);
            }
            c = MediaCodec.createDecoderByType(f.getString(MediaFormat.KEY_MIME));
            c.configure(f, null, null, 0);
            c.start();
            codec = c;
        } catch (IOException | RuntimeException e) {
            if (c != null) c.release();
            extractor.release();
            throw e;
        }
    }

    private static int get(MediaFormat f, String key, int def) {
        try {
            return f.containsKey(key) ? f.getInteger(key) : def;
        } catch (RuntimeException e) {
            return def;
        }
    }

    private void readColor(MediaFormat f) {
        int std = get(f, MediaFormat.KEY_COLOR_STANDARD, 0);
        if (std == 0) {
            bt601 = Math.min(width, height) < 720;
        } else {
            bt601 = std == MediaFormat.COLOR_STANDARD_BT601_PAL || std == MediaFormat.COLOR_STANDARD_BT601_NTSC;
        }
        full = get(f, MediaFormat.KEY_COLOR_RANGE, 0) == MediaFormat.COLOR_RANGE_FULL;
    }

    private void seek(long us) {
        extractor.seekTo(us, MediaExtractor.SEEK_TO_PREVIOUS_SYNC);
        codec.flush();
        cur = next = -1;
        curUs = nextUs = -1;
        inputDone = outputDone = false;
    }

    /** Dalsi dekodovany snimek do next, false na konci videa. */
    private boolean pull() throws IOException {
        long limit = SystemClock.elapsedRealtime() + 6000;
        while (!outputDone) {
            if (SystemClock.elapsedRealtime() > limit) throw new IOException("Dekodér neodpovídá");
            if (!inputDone) {
                int in = codec.dequeueInputBuffer(0);
                if (in >= 0) {
                    ByteBuffer b = codec.getInputBuffer(in);
                    int n = b == null ? -1 : extractor.readSampleData(b, 0);
                    if (n < 0) {
                        codec.queueInputBuffer(in, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM);
                        inputDone = true;
                    } else {
                        codec.queueInputBuffer(in, 0, n, extractor.getSampleTime(), 0);
                        extractor.advance();
                    }
                }
            }
            int out = codec.dequeueOutputBuffer(info, 5000);
            if (out == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                MediaFormat f = codec.getOutputFormat();
                if (f.containsKey(MediaFormat.KEY_COLOR_STANDARD)) readColor(f);
                known = true;
                if (hdr && get(f, MediaFormat.KEY_COLOR_TRANSFER, 0) == MediaFormat.COLOR_TRANSFER_SDR_VIDEO) hdr = false;
            } else if (out >= 0) {
                if ((info.flags & MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) outputDone = true;
                if (info.size > 0) {
                    next = out;
                    nextUs = info.presentationTimeUs;
                    return true;
                }
                codec.releaseOutputBuffer(out, false);
            }
        }
        return false;
    }

    /** Ma smysl zkouset frame: bezne video, nebo HDR, u ktereho jeste nevime, jestli ho telefon prevede. */
    boolean usable() {
        return !hdr || (!known && Build.VERSION.SDK_INT >= 31);
    }

    /** Snimek, ktery je v case us na obrazovce, jako RGBA o rozmerech w x h (uz otoceny). Null = zustalo HDR. */
    byte[] frame(long us, int w, int h) throws IOException {
        if (cur < 0 || us < curUs || us > curUs + 1500000) seek(us);
        while (true) {
            if (next < 0 && !pull()) break;
            if (cur >= 0 && nextUs > us) break;
            if (cur >= 0) codec.releaseOutputBuffer(cur, false);
            cur = next;
            curUs = nextUs;
            next = -1;
            if (curUs > us) break; // pred prvnim snimkem
        }
        if (cur < 0) throw new IOException("Snímek z videa se nepodařilo načíst");
        if (hdr) {
            known = true;
            return null;
        }
        Image img = codec.getOutputImage(cur);
        if (img == null) throw new IOException("Snímek z videa se nepodařilo načíst");
        try {
            return convert(img, w, h);
        } finally {
            img.close();
        }
    }

    private static byte[] bytes(ByteBuffer b) {
        ByteBuffer d = b.duplicate();
        d.rewind();
        byte[] a = new byte[d.remaining()];
        d.get(a);
        return a;
    }

    private static byte clamp(float v) {
        return (byte) (v <= 0 ? 0 : (v >= 255 ? 255 : (int) (v + 0.5f)));
    }

    private byte[] convert(Image img, int outW, int outH) {
        Rect crop = img.getCropRect();
        int sw = crop.width() > 0 ? Math.min(crop.width(), width) : width;
        int sh = crop.height() > 0 ? Math.min(crop.height(), height) : height;
        Image.Plane[] p = img.getPlanes();
        byte[] yy = bytes(p[0].getBuffer()), uu = bytes(p[1].getBuffer()), vv = bytes(p[2].getBuffer());
        int yr = p[0].getRowStride(), ur = p[1].getRowStride(), vr = p[2].getRowStride();
        int yp = p[0].getPixelStride(), up = p[1].getPixelStride(), vp = p[2].getPixelStride();
        int hi = img.getFormat() == P010 ? 1 : 0; // 10 bitu: staci horni bajt
        boolean swap = rotation == 90 || rotation == 270;
        int dw = swap ? sh : sw, dh = swap ? sw : sh;
        double kx = dw / (double) outW, ky = dh / (double) outH;
        int nx = Math.min(4, Math.max(1, (int) Math.ceil(kx))), ny = Math.min(4, Math.max(1, (int) Math.ceil(ky)));
        float inv = 1f / (nx * ny);
        float yo = full ? 0 : 16, ys = full ? 1 : 255f / 219f, cs = full ? 1 : 255f / 224f;
        float rv = 1.5748f, gu = -0.1873f, gv = -0.4681f, bu = 1.8556f;
        if (bt601) {
            rv = 1.402f;
            gu = -0.344136f;
            gv = -0.714136f;
            bu = 1.772f;
        }
        byte[] out = new byte[outW * outH * 4];
        int o = 0;
        for (int y = 0; y < outH; y++) {
            for (int x = 0; x < outW; x++) {
                int a = 0, b = 0, c = 0;
                for (int j = 0; j < ny; j++) {
                    int dy = Math.min(dh - 1, (int) ((y + (j + 0.5) / ny) * ky));
                    for (int i = 0; i < nx; i++) {
                        int dx = Math.min(dw - 1, (int) ((x + (i + 0.5) / nx) * kx));
                        int px, py;
                        switch (rotation) {
                            case 90:
                                px = dy;
                                py = sh - 1 - dx;
                                break;
                            case 180:
                                px = sw - 1 - dx;
                                py = sh - 1 - dy;
                                break;
                            case 270:
                                px = sw - 1 - dy;
                                py = dx;
                                break;
                            default:
                                px = dx;
                                py = dy;
                        }
                        px += crop.left;
                        py += crop.top;
                        a += yy[py * yr + px * yp + hi] & 255;
                        b += uu[(py >> 1) * ur + (px >> 1) * up + hi] & 255;
                        c += vv[(py >> 1) * vr + (px >> 1) * vp + hi] & 255;
                    }
                }
                float l = (a * inv - yo) * ys, u = (b * inv - 128) * cs, v = (c * inv - 128) * cs;
                out[o] = clamp(l + rv * v);
                out[o + 1] = clamp(l + gu * u + gv * v);
                out[o + 2] = clamp(l + bu * u);
                out[o + 3] = (byte) 255;
                o += 4;
            }
        }
        return out;
    }

    void release() {
        try {
            codec.stop();
        } catch (RuntimeException ignored) {
        }
        codec.release();
        extractor.release();
    }
}
