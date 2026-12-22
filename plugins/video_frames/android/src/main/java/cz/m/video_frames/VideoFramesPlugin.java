package cz.m.video_frames;

import android.graphics.Bitmap;
import android.media.MediaMetadataRetriever;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;

import androidx.annotation.NonNull;

import java.nio.ByteBuffer;
import java.util.HashMap;
import java.util.Map;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

import io.flutter.embedding.engine.plugins.FlutterPlugin;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;

/**
 * Snimky z videa. Bezne video dekoduje rovnou MediaCodec (rychle), HDR a vse,
 * co se tak nepovede, prevezme MediaMetadataRetriever.
 */
public class VideoFramesPlugin implements FlutterPlugin, MethodChannel.MethodCallHandler {
    private MethodChannel channel;
    private ExecutorService worker;
    private final Handler main = new Handler(Looper.getMainLooper());

    private MediaMetadataRetriever retriever;
    private String path;
    private int width;
    private int height;
    private int durationMs;
    private Decoder decoder;
    private boolean decoderFailed;

    @Override
    public void onAttachedToEngine(@NonNull FlutterPluginBinding binding) {
        worker = Executors.newSingleThreadExecutor();
        channel = new MethodChannel(binding.getBinaryMessenger(), "cz.m.video_frames");
        channel.setMethodCallHandler(this);
    }

    @Override
    public void onDetachedFromEngine(@NonNull FlutterPluginBinding binding) {
        channel.setMethodCallHandler(null);
        worker.execute(this::close);
        worker.shutdown();
    }

    @Override
    public void onMethodCall(@NonNull MethodCall call, @NonNull MethodChannel.Result result) {
        worker.execute(() -> {
            try {
                final Object out;
                switch (call.method) {
                    case "open":
                        open(call.argument("path"));
                        out = info();
                        break;
                    case "frame": {
                        Number ms = call.argument("ms");
                        Number maxW = call.argument("maxW");
                        out = frame(call.argument("path"), ms == null ? 0 : ms.longValue(), maxW == null ? 640 : maxW.intValue());
                        break;
                    }
                    case "close":
                        close();
                        out = null;
                        break;
                    default:
                        main.post(result::notImplemented);
                        return;
                }
                main.post(() -> result.success(out));
            } catch (Throwable e) {
                final String text = e.getMessage() == null ? e.toString() : e.getMessage();
                main.post(() -> result.error("video", text, null));
            }
        });
    }

    private int meta(int key) {
        String s = retriever.extractMetadata(key);
        try {
            return s == null ? 0 : (int) Double.parseDouble(s);
        } catch (NumberFormatException e) {
            return 0;
        }
    }

    private void open(String p) throws Exception {
        if (retriever != null && p.equals(path)) return;
        close();
        MediaMetadataRetriever r = new MediaMetadataRetriever();
        try {
            r.setDataSource(p);
        } catch (RuntimeException e) {
            r.release();
            throw new Exception("Video se nepodařilo otevřít");
        }
        retriever = r;
        path = p;
        width = meta(MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH);
        height = meta(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT);
        durationMs = meta(MediaMetadataRetriever.METADATA_KEY_DURATION);
        int rot = meta(MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION);
        if (rot == 90 || rot == 270) {
            int t = width;
            width = height;
            height = t;
        }
        if (width <= 0 || height <= 0) {
            close();
            throw new Exception("Video nemá obrazovou stopu nebo ho systém neumí přehrát");
        }
    }

    private Map<String, Object> info() {
        Map<String, Object> m = new HashMap<>();
        m.put("w", width);
        m.put("h", height);
        m.put("ms", durationMs);
        return m;
    }

    private Map<String, Object> frame(String p, long ms, int maxW) throws Exception {
        open(p);
        double k = Math.min(1.0, (double) maxW / width);
        int w = Math.max(2, (int) Math.round(width * k));
        int h = Math.max(2, (int) Math.round(height * k));
        long us = Math.max(0, ms) * 1000L;
        if (!decoderFailed) {
            try {
                if (decoder == null) decoder = new Decoder(p);
                if (!decoder.hdr) return picture(w, h, decoder.frame(us, w, h));
            } catch (Exception e) {
                android.util.Log.w("MLAB", "MediaCodec: " + e);
                closeDecoder();
                decoderFailed = true;
            }
        }
        Bitmap b = grab(us, w, h);
        if (b == null && decoder != null) return picture(w, h, decoder.frame(us, w, h));
        if (b == null) throw new Exception("Snímek z videa se nepodařilo načíst");
        if (b.getWidth() != w || b.getHeight() != h) {
            Bitmap c = Bitmap.createScaledBitmap(b, w, h, true);
            if (c != b) b.recycle();
            b = c;
        }
        ByteBuffer buf = ByteBuffer.allocate(w * h * 4);
        b.copyPixelsToBuffer(buf);
        b.recycle();
        return picture(w, h, buf.array());
    }

    private static Map<String, Object> picture(int w, int h, byte[] rgba) {
        Map<String, Object> m = new HashMap<>();
        m.put("w", w);
        m.put("h", h);
        m.put("rgba", rgba);
        return m;
    }

    private Bitmap grab(long us, int w, int h) {
        Bitmap b = null;
        // na uplnem konci nemusi byt snimek: zkusit o kousek driv a pak nejblizsi klicovy
        for (int i = 0; i < 4 && b == null; i++) {
            long t = Math.max(0, us - i * 60000L);
            int opt = i < 3 ? MediaMetadataRetriever.OPTION_CLOSEST : MediaMetadataRetriever.OPTION_CLOSEST_SYNC;
            b = Build.VERSION.SDK_INT >= 27
                    ? retriever.getScaledFrameAtTime(t, opt, w, h)
                    : retriever.getFrameAtTime(t, opt);
        }
        if (b != null && b.getConfig() != Bitmap.Config.ARGB_8888) {
            Bitmap c = b.copy(Bitmap.Config.ARGB_8888, false);
            b.recycle();
            b = c;
        }
        return b;
    }

    private void closeDecoder() {
        if (decoder != null) decoder.release();
        decoder = null;
    }

    private void close() {
        path = null;
        closeDecoder();
        decoderFailed = false;
        if (retriever == null) return;
        try {
            retriever.release();
        } catch (Exception ignored) {
        }
        retriever = null;
    }
}
