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
import java.util.Arrays;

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
    private final MediaFormat format;
    private boolean fed; // dekoder uz dostal nejaka data
    private boolean known; // vystupni format uz dekoder oznamil
    private boolean stays; // HDR zustalo HDR

    /** Snimek zkopirovany z dekoderu. Bufery dekoderu se nikdy nedrzi: ma jich malo. */
    private static class Raw {
        long us;
        final byte[][] data = new byte[3][];
        final int[] row = new int[3];
        final int[] step = new int[3];
        Rect crop;
        int format;
    }

    private static final long KEEP_US = 120000; // starsi snimky se pri doskakovani jen preskoci, kopie stoji cas

    private Raw cur; // posledni snimek s casem <= pozadovany
    private Raw ahead; // prvni snimek po nem
    private Raw spare;
    private int out = -1;
    private final long base; // cas prvniho snimku
    boolean first = true; // jeste nevydal zadny snimek
    // pro zaznam, kdyz se neco nepovede
    private long seekedTo;
    private int samples;
    private int outputs;
    private boolean inputDone;
    private ByteBuffer sample; // nacteny vzorek, ktery ceka na misto v dekoderu
    private int sampleSize = NONE;
    private static final int NONE = -2;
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
            base = Build.VERSION.SDK_INT < 30 ? firstTime(path) : 0;
            f.setInteger(MediaFormat.KEY_COLOR_FORMAT, MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420Flexible);
            if (hdr && Build.VERSION.SDK_INT >= 31) {
                f.setInteger(MediaFormat.KEY_COLOR_TRANSFER_REQUEST, MediaFormat.COLOR_TRANSFER_SDR_VIDEO);
            }
            c = MediaCodec.createDecoderByType(f.getString(MediaFormat.KEY_MIME));
            c.configure(f, null, null, 0);
            c.start();
            codec = c;
            format = f;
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

    /** Starsi Android nectou edit list a cely obraz je posunuty o par snimku: zjisti, kdy zacina prvni. */
    private static long firstTime(String path) {
        long[] t = times(path, 8);
        return t.length > 0 && t[0] <= 200000 ? t[0] : 0;
    }

    /** Snimky za sekundu podle skutecnych casu (udaj v hlavicce casto chybi), 0 = nezname. */
    static double frameRate(String path) {
        long[] t = times(path, 90);
        if (t.length < 4) return 0;
        long[] d = new long[t.length - 1];
        for (int i = 0; i < d.length; i++) d[i] = t[i + 1] - t[i];
        // prumer kolem medianu: vypadky a zaokrouhlene casy vysledek nezkresli
        Arrays.sort(d);
        double sum = 0;
        int n = 0;
        for (int i = d.length / 4; i <= d.length * 3 / 4 && i < d.length; i++, n++) sum += d[i];
        return sum <= 0 ? 0 : 1e6 * n / sum;
    }

    /** Serazene casy prvnich snimku. Vlastni extractor: Android 7 se v tom hlavnim neumi vratit na zacatek. */
    private static long[] times(String path, int max) {
        MediaExtractor e = new MediaExtractor();
        long[] t = new long[max];
        int n = 0;
        try {
            e.setDataSource(path);
            for (int i = 0; i < e.getTrackCount(); i++) {
                String mime = e.getTrackFormat(i).getString(MediaFormat.KEY_MIME);
                if (mime != null && mime.startsWith("video/")) {
                    e.selectTrack(i);
                    break;
                }
            }
            while (n < max) {
                long s = e.getSampleTime();
                if (s < 0) break;
                t[n++] = s;
                if (!e.advance()) break;
            }
        } catch (IOException | RuntimeException x) {
            n = 0;
        } finally {
            e.release();
        }
        t = Arrays.copyOf(t, n);
        Arrays.sort(t);
        return t;
    }

    private void seek(long us) {
        extractor.seekTo(us, MediaExtractor.SEEK_TO_PREVIOUS_SYNC);
        // stary Android pred prvnim klicovym snimkem nenajde nic
        if (extractor.getSampleTime() < 0) extractor.seekTo(us, MediaExtractor.SEEK_TO_CLOSEST_SYNC);
        if (extractor.getSampleTime() < 0) extractor.seekTo(0, MediaExtractor.SEEK_TO_CLOSEST_SYNC);
        seekedTo = extractor.getSampleTime();
        samples = outputs = 0;
        // Flush pred prvnim vystupem zahodi hlavicku videa (SPS a PPS) a dekoder pak ceka donekonecna:
        // cerstvy dekoder se nechava byt, rozjety bez vystupu se nastartuje znovu.
        if (fed) {
            if (known) {
                codec.flush();
            } else {
                codec.stop();
                codec.configure(format, null, null, 0);
                codec.start();
            }
            fed = false;
        }
        cur = ahead = null;
        sampleSize = NONE;
        inputDone = outputDone = false;
    }

    private int readSample() throws IOException {
        long need = Math.max(get(format, MediaFormat.KEY_MAX_INPUT_SIZE, 0), 1 << 18);
        if (Build.VERSION.SDK_INT >= 28) {
            need = Math.max(need, extractor.getSampleSize());
        } else {
            need = Math.max(need, width * (long) height * 3 / 2);
        }
        if (need > (128 << 20)) throw new IOException("Snímek videa je příliš velký");
        if (sample == null || sample.capacity() < need) sample = ByteBuffer.allocateDirect((int) need);
        sample.clear();
        int n = extractor.readSampleData(sample, 0);
        sample.clear();
        if (n > 0) sample.limit(n);
        return n;
    }

    /** Dalsi dekodovany snimek do out a info, false na konci videa. */
    private boolean pull() throws IOException {
        long limit = SystemClock.elapsedRealtime() + 4000;
        while (!outputDone) {
            if (SystemClock.elapsedRealtime() > limit) throw new IOException("Dekodér neodpovídá");
            if (!inputDone) {
                // Ze souboru se cte do vlastni pameti. Kdyz dekoder uprostred cteni skonci chybou, system mu bufer
                // sebere a zapis primo do nej by shodil celou aplikaci.
                if (sampleSize == NONE) sampleSize = readSample();
                int in = codec.dequeueInputBuffer(0);
                if (in >= 0) {
                    fed = true;
                    int n = sampleSize;
                    sampleSize = NONE;
                    if (n >= 0) {
                        ByteBuffer b = codec.getInputBuffer(in);
                        if (b == null || b.capacity() < n) throw new IOException("Dekodér nemá místo na snímek");
                        b.clear();
                        b.put(sample);
                    }
                    if (n < 0) {
                        codec.queueInputBuffer(in, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM);
                        inputDone = true;
                    } else {
                        samples++;
                        codec.queueInputBuffer(in, 0, n, extractor.getSampleTime(), 0);
                        extractor.advance();
                    }
                }
            }
            out = codec.dequeueOutputBuffer(info, 5000);
            if (out == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                MediaFormat f = codec.getOutputFormat();
                if (f.containsKey(MediaFormat.KEY_COLOR_STANDARD)) readColor(f);
                known = true;
                if (hdr && get(f, MediaFormat.KEY_COLOR_TRANSFER, 0) == MediaFormat.COLOR_TRANSFER_SDR_VIDEO) hdr = false;
            } else if (out >= 0) {
                outputs++;
                if ((info.flags & MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) outputDone = true;
                if (info.size > 0) return true;
                codec.releaseOutputBuffer(out, false);
            }
        }
        return false;
    }

    /** Ma smysl zkouset frame: bezne video, nebo HDR, u ktereho jeste nevime, jestli ho telefon prevede. */
    boolean usable() {
        return !hdr || (!stays && Build.VERSION.SDK_INT >= 31);
    }

    /** Pred Androidem 9 extractor v rozjetem videu neumi spolehlive skocit jinam. */
    private static final boolean OLD = Build.VERSION.SDK_INT < 28;

    /** Na tenhle cas uz nejde dojet dopredu. */
    private boolean jumps(long us) {
        if (cur == null && ahead == null) return true;
        return cur != null ? us < cur.us || us > cur.us + 1500000 : us > ahead.us + 1500000;
    }

    /** Skok, pro ktery je potreba otevrit dekoder znovu. */
    boolean mustReopen(long time) {
        return OLD && fed && jumps(time + base);
    }

    /** Snimek, ktery je v case us na obrazovce, jako RGBA o rozmerech w x h (uz otoceny). Null = zustalo HDR. */
    byte[] frame(long time, int w, int h) throws IOException {
        long us = time + base;
        if (jumps(us)) seek(us);
        if (!advance(us, OLD)) {
            // mezera mezi snimky delsi nez KEEP_US: znovu a nic nepreskakovat
            seek(us);
            advance(us, true);
        }
        Raw r = cur != null ? cur : ahead; // pred prvnim snimkem se ukaze prvni
        if (r == null) {
            throw new IOException("zadny snimek v " + us + ", skok na " + seekedTo + ", vstup " + samples + ", vystup " + outputs
                    + ", velikost " + info.size + ", format " + codec.getOutputFormat());
        }
        if (hdr) {
            stays = true;
            return null;
        }
        first = false;
        return convert(r, w, h);
    }

    /** Dojede na snimek platny v case us. False, kdyz preskocil i ten spravny. */
    private boolean advance(long us, boolean keepAll) throws IOException {
        boolean skipped = false;
        while (true) {
            if (ahead != null) {
                if (ahead.us > us) break;
                if (cur != null) spare = cur;
                cur = ahead;
                ahead = null;
                skipped = false;
            }
            if (!pull()) break;
            long t = info.presentationTimeUs;
            try {
                if (t <= us && !keepAll && us - t > KEEP_US) {
                    if (cur != null) spare = cur;
                    cur = null;
                    skipped = true;
                } else {
                    ahead = copy(t);
                }
            } finally {
                codec.releaseOutputBuffer(out, false);
            }
        }
        return cur != null || !skipped;
    }

    private Raw copy(long us) throws IOException {
        Image img = codec.getOutputImage(out);
        Raw r = spare != null ? spare : new Raw();
        spare = null;
        r.us = us;
        if (img == null) return copyBuffer(r);
        try {
            r.crop = img.getCropRect();
            r.format = img.getFormat();
            Image.Plane[] p = img.getPlanes();
            for (int i = 0; i < 3; i++) {
                r.data[i] = bytes(p[i].getBuffer(), r.data[i]);
                r.row[i] = p[i].getRowStride();
                r.step[i] = p[i].getPixelStride();
            }
            return r;
        } finally {
            img.close();
        }
    }

    /** Starsi telefony (Android 7) nevraci Image: roviny se vyberou z buferu podle vystupniho formatu. */
    private Raw copyBuffer(Raw r) throws IOException {
        ByteBuffer b = codec.getOutputBuffer(out);
        MediaFormat f = codec.getOutputFormat(out);
        int color = get(f, MediaFormat.KEY_COLOR_FORMAT, 0);
        int w = get(f, MediaFormat.KEY_WIDTH, width), h = get(f, MediaFormat.KEY_HEIGHT, height);
        int stride = Math.max(w, get(f, "stride", w)), slice = Math.max(h, get(f, "slice-height", h));
        boolean planar = color == MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420Planar;
        boolean semi = color == MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420SemiPlanar
                || color == 0x7FA30C04; // QCOM NV12
        if (b == null || (!planar && !semi)) throw new IOException("Formát snímku " + color);
        b.position(info.offset);
        b.limit(info.offset + info.size);
        byte[] a = new byte[info.size];
        b.get(a);
        int ys = stride * slice, cs = (stride + 1) / 2, ch = (slice + 1) / 2;
        if (a.length < ys + (planar ? cs * ch + cs * (h / 2) : stride * (h / 2))) {
            // nektere kodeky hlasi zarovnani, ktere v buferu neni
            stride = w;
            slice = h;
            ys = w * h;
            cs = (w + 1) / 2;
            ch = (h + 1) / 2;
        }
        r.format = 0;
        r.crop = new Rect(get(f, "crop-left", 0), get(f, "crop-top", 0), get(f, "crop-right", width - 1) + 1, get(f, "crop-bottom", height - 1) + 1);
        r.data[0] = a;
        r.row[0] = stride;
        r.step[0] = 1;
        int u = ys, v = planar ? ys + cs * ch : ys + 1;
        r.data[1] = Arrays.copyOfRange(a, u, a.length);
        r.data[2] = Arrays.copyOfRange(a, v, a.length);
        r.row[1] = r.row[2] = planar ? cs : stride;
        r.step[1] = r.step[2] = planar ? 1 : 2;
        return r;
    }

    private static byte[] bytes(ByteBuffer b, byte[] old) {
        ByteBuffer d = b.duplicate();
        d.rewind();
        byte[] a = old != null && old.length == d.remaining() ? old : new byte[d.remaining()];
        d.get(a);
        return a;
    }

    private static byte clamp(float v) {
        return (byte) (v <= 0 ? 0 : (v >= 255 ? 255 : (int) (v + 0.5f)));
    }

    private byte[] convert(Raw r, int outW, int outH) {
        Rect crop = r.crop;
        int sw = crop.width() > 0 ? Math.min(crop.width(), width) : width;
        int sh = crop.height() > 0 ? Math.min(crop.height(), height) : height;
        byte[] yy = r.data[0], uu = r.data[1], vv = r.data[2];
        int yr = r.row[0], ur = r.row[1], vr = r.row[2];
        int yp = r.step[0], up = r.step[1], vp = r.step[2];
        int hi = r.format == P010 ? 1 : 0; // 10 bitu: staci horni bajt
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
        byte[] rgba = new byte[outW * outH * 4];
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
                rgba[o] = clamp(l + rv * v);
                rgba[o + 1] = clamp(l + gu * u + gv * v);
                rgba[o + 2] = clamp(l + bu * u);
                rgba[o + 3] = (byte) 255;
                o += 4;
            }
        }
        return rgba;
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
