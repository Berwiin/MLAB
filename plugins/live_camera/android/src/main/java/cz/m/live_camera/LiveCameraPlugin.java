package cz.m.live_camera;

import android.Manifest;
import android.app.Activity;
import android.content.pm.PackageManager;
import android.content.Context;
import android.graphics.Bitmap;
import android.hardware.Sensor;
import android.hardware.SensorEvent;
import android.hardware.SensorEventListener;
import android.hardware.SensorManager;
import android.hardware.camera2.CaptureRequest;
import android.os.Handler;
import android.os.Looper;
import android.util.Range;
import android.util.Rational;
import android.view.OrientationEventListener;
import android.view.Surface;

import androidx.annotation.NonNull;
import androidx.annotation.OptIn;
import androidx.camera.camera2.interop.Camera2CameraControl;
import androidx.camera.camera2.interop.CaptureRequestOptions;
import androidx.camera.camera2.interop.ExperimentalCamera2Interop;
import androidx.camera.core.AspectRatio;
import androidx.camera.core.Camera;
import androidx.camera.core.CameraSelector;
import androidx.camera.core.DisplayOrientedMeteringPointFactory;
import androidx.camera.core.ExposureState;
import androidx.camera.core.FocusMeteringAction;
import androidx.camera.core.ImageAnalysis;
import androidx.camera.core.ImageCapture;
import androidx.camera.core.ImageCaptureException;
import androidx.camera.core.ImageProxy;
import androidx.camera.core.MeteringPoint;
import androidx.camera.core.ZoomState;
import androidx.camera.core.resolutionselector.AspectRatioStrategy;
import androidx.camera.core.resolutionselector.ResolutionSelector;
import androidx.camera.core.resolutionselector.ResolutionStrategy;
import androidx.camera.lifecycle.ProcessCameraProvider;
import androidx.core.app.ActivityCompat;
import androidx.core.content.ContextCompat;
import androidx.lifecycle.Lifecycle;
import androidx.lifecycle.LifecycleOwner;
import androidx.lifecycle.LifecycleRegistry;

import com.google.common.util.concurrent.ListenableFuture;

import java.io.File;
import java.nio.ByteBuffer;
import java.util.HashMap;
import java.util.Map;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

import io.flutter.embedding.engine.plugins.FlutterPlugin;
import io.flutter.embedding.engine.plugins.activity.ActivityAware;
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;
import io.flutter.plugin.common.PluginRegistry;

/** Fotak pres CameraX: zivy obraz jako male RGBA snimky na vyzadani, fotka v plnem rozliseni. */
public class LiveCameraPlugin implements FlutterPlugin, ActivityAware, MethodChannel.MethodCallHandler, PluginRegistry.RequestPermissionsResultListener {
    private static final int ASK = 7431;

    private MethodChannel channel;
    private ActivityPluginBinding binding;
    private final Handler main = new Handler(Looper.getMainLooper());
    private ExecutorService worker;

    private ProcessCameraProvider provider;
    private Owner owner;
    private Camera camera;
    private ImageCapture photo;
    private OrientationEventListener tilt;
    private volatile int turn;
    private volatile int roll = -1; // stupne doleva od polohy na vysku, -1 = nejde urcit
    private SensorManager sensors;
    private volatile float[] pose; // osy telefonu ve svete, 3 x 3 po radcich
    private int poseRun;
    private boolean gyro;
    private boolean front;
    private MethodChannel.Result asking;
    private boolean askingFront;

    // posledni snimek zivého obrazu
    private final Object gate = new Object();
    private ImageProxy last;

    /** Vlastni zivotni cyklus: fotak bezi jen mezi open a close. */
    private static class Owner implements LifecycleOwner {
        final LifecycleRegistry reg = new LifecycleRegistry(this);

        @NonNull
        @Override
        public Lifecycle getLifecycle() {
            return reg;
        }
    }

    @Override
    public void onAttachedToEngine(@NonNull FlutterPluginBinding b) {
        worker = Executors.newSingleThreadExecutor();
        channel = new MethodChannel(b.getBinaryMessenger(), "cz.m.live_camera");
        channel.setMethodCallHandler(this);
    }

    @Override
    public void onDetachedFromEngine(@NonNull FlutterPluginBinding b) {
        channel.setMethodCallHandler(null);
        stop();
        stopPose();
        worker.shutdown();
    }

    @Override
    public void onAttachedToActivity(@NonNull ActivityPluginBinding b) {
        binding = b;
        b.addRequestPermissionsResultListener(this);
    }

    @Override
    public void onDetachedFromActivity() {
        stop();
        stopPose();
        if (binding != null) binding.removeRequestPermissionsResultListener(this);
        binding = null;
    }

    @Override
    public void onReattachedToActivityForConfigChanges(@NonNull ActivityPluginBinding b) {
        onAttachedToActivity(b);
    }

    @Override
    public void onDetachedFromActivityForConfigChanges() {
        onDetachedFromActivity();
    }

    @Override
    public boolean onRequestPermissionsResult(int code, @NonNull String[] names, @NonNull int[] grants) {
        if (code != ASK) return false;
        MethodChannel.Result r = asking;
        asking = null;
        if (r == null) return true;
        if (grants.length > 0 && grants[0] == PackageManager.PERMISSION_GRANTED) {
            start(askingFront, r);
        } else {
            r.error("denied", "MLAB nemá povolený fotoaparát. Povol ho v Nastavení telefonu.", null);
        }
        return true;
    }

    private static double num(MethodCall c, String key, double def) {
        Number n = c.argument(key);
        return n == null ? def : n.doubleValue();
    }

    @Override
    public void onMethodCall(@NonNull MethodCall call, @NonNull MethodChannel.Result result) {
        switch (call.method) {
            case "open": {
                Activity a = binding == null ? null : binding.getActivity();
                if (a == null || !a.getPackageManager().hasSystemFeature(PackageManager.FEATURE_CAMERA_ANY)) {
                    result.error("none", "Tohle zařízení nemá fotoaparát", null);
                    return;
                }
                boolean f = Boolean.TRUE.equals(call.argument("front"));
                if (ContextCompat.checkSelfPermission(a, Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED) {
                    start(f, result);
                } else {
                    asking = result;
                    askingFront = f;
                    ActivityCompat.requestPermissions(a, new String[]{Manifest.permission.CAMERA}, ASK);
                }
                break;
            }
            case "grab": {
                int w = (int) num(call, "width", 480);
                worker.execute(() -> {
                    Object out = null;
                    try {
                        out = grab(w);
                    } catch (RuntimeException e) {
                        android.util.Log.w("MLAB", "fotak: " + e);
                    }
                    final Object o = out;
                    main.post(() -> result.success(o));
                });
                break;
            }
            case "capture":
                capture(call.argument("path"), (int) num(call, "flash", 0), result);
                break;
            case "zoom":
                if (camera != null) {
                    ZoomState z = camera.getCameraInfo().getZoomState().getValue();
                    float v = (float) num(call, "z", 1);
                    if (z != null) v = Math.max(z.getMinZoomRatio(), Math.min(z.getMaxZoomRatio(), v));
                    camera.getCameraControl().setZoomRatio(v);
                }
                result.success(null);
                break;
            case "ev":
                if (camera != null) {
                    ExposureState e = camera.getCameraInfo().getExposureState();
                    Rational step = e.getExposureCompensationStep();
                    if (e.isExposureCompensationSupported() && step.doubleValue() > 0) {
                        Range<Integer> r = e.getExposureCompensationRange();
                        camera.getCameraControl().setExposureCompensationIndex(r.clamp((int) Math.round(num(call, "v", 0) / step.doubleValue())));
                    }
                }
                result.success(null);
                break;
            case "meter":
                meter(call);
                result.success(null);
                break;
            case "close":
                stop();
                if (!Boolean.TRUE.equals(call.argument("keep"))) stopPose();
                result.success(null);
                break;
            default:
                result.notImplemented();
        }
    }

    @SuppressWarnings("deprecation")
    private MeteringPoint point(double x, double y) {
        return new DisplayOrientedMeteringPointFactory(binding.getActivity().getWindowManager().getDefaultDisplay(), camera.getCameraInfo(), 1f, 1f)
                .createPoint((float) x, (float) y);
    }

    private int meterRun;

    @OptIn(markerClass = ExperimentalCamera2Interop.class)
    private void hold(boolean ae, boolean wb) {
        if (camera == null) return;
        Camera2CameraControl.from(camera.getCameraControl()).setCaptureRequestOptions(new CaptureRequestOptions.Builder()
                .setCaptureRequestOption(CaptureRequest.CONTROL_AE_LOCK, ae)
                .setCaptureRequestOption(CaptureRequest.CONTROL_AWB_LOCK, wb)
                .build());
    }

    /** Ostreni a mereni jasu, kazde ve svem bode a se svym zamkem. */
    private void meter(MethodCall call) {
        if (camera == null) return;
        final boolean afLock = Boolean.TRUE.equals(call.argument("afLock")), aeLock = Boolean.TRUE.equals(call.argument("aeLock"));
        final boolean wbLock = Boolean.TRUE.equals(call.argument("wbLock"));
        final boolean remeter = Boolean.TRUE.equals(call.argument("remeter")), refocus = Boolean.TRUE.equals(call.argument("refocus"));
        final boolean af = call.argument("fx") != null, ae = call.argument("ex") != null;
        final int my = ++meterRun;
        try {
            hold(aeLock && !remeter, wbLock);
            if (!af && !ae && !afLock) {
                camera.getCameraControl().cancelFocusAndMetering();
            } else if (refocus || remeter || (afLock && !af)) {
                // CameraX zna jen spolecne nastaveni obou bodu, ostrost se proto pri zmene jasu overi znovu na svem miste
                double fx = num(call, "fx", 0.5), fy = num(call, "fy", 0.5), ex = num(call, "ex", 0.5), ey = num(call, "ey", 0.5);
                FocusMeteringAction.Builder b = new FocusMeteringAction.Builder(point(fx, fy), FocusMeteringAction.FLAG_AF)
                        .addPoint(point(ex, ey), FocusMeteringAction.FLAG_AE | FocusMeteringAction.FLAG_AWB);
                if (afLock || aeLock || fx != ex || fy != ey) b.disableAutoCancel();
                camera.getCameraControl().startFocusAndMetering(b.build());
            }
            if (aeLock && remeter) {
                // nejdriv zmerit novy bod, az potom jas zamknout
                main.postDelayed(() -> {
                    if (my == meterRun) hold(true, wbLock);
                }, 900);
            }
        } catch (RuntimeException e) {
            android.util.Log.w("MLAB", "ostreni: " + e);
        }
    }

    private void stop() {
        meterRun++;
        if (tilt != null) tilt.disable();
        tilt = null;
        if (owner != null) owner.reg.setCurrentState(Lifecycle.State.DESTROYED);
        owner = null;
        if (provider != null) provider.unbindAll();
        camera = null;
        photo = null;
        synchronized (gate) {
            if (last != null) last.close();
            last = null;
        }
    }

    private void start(boolean wantFront, MethodChannel.Result result) {
        stop();
        final Activity a = binding.getActivity();
        final ListenableFuture<ProcessCameraProvider> f = ProcessCameraProvider.getInstance(a.getApplicationContext());
        f.addListener(() -> {
            try {
                provider = f.get();
                boolean hasFront = provider.hasCamera(CameraSelector.DEFAULT_FRONT_CAMERA), hasBack = provider.hasCamera(CameraSelector.DEFAULT_BACK_CAMERA);
                if (!hasFront && !hasBack) {
                    result.error("none", "Tohle zařízení nemá fotoaparát", null);
                    return;
                }
                front = (wantFront && hasFront) || !hasBack;
                bind(a);
                ZoomState z = camera.getCameraInfo().getZoomState().getValue();
                ExposureState e = camera.getCameraInfo().getExposureState();
                double step = e.isExposureCompensationSupported() ? e.getExposureCompensationStep().doubleValue() : 0;
                Map<String, Object> m = new HashMap<>();
                m.put("minZoom", z == null ? 1.0 : (double) z.getMinZoomRatio());
                m.put("maxZoom", z == null ? 1.0 : Math.min(15.0, z.getMaxZoomRatio()));
                m.put("flash", camera.getCameraInfo().hasFlashUnit());
                m.put("minEv", Math.max(-3.0, e.getExposureCompensationRange().getLower() * step));
                m.put("maxEv", Math.min(3.0, e.getExposureCompensationRange().getUpper() * step));
                m.put("hasFront", hasFront && hasBack);
                result.success(m);
            } catch (Exception e) {
                android.util.Log.w("MLAB", "fotak: " + e);
                stop();
                result.error("busy", "Fotoaparát se nepodařilo spustit", e.toString());
            }
        }, ContextCompat.getMainExecutor(a));
    }

    private void bind(Activity a) {
        AspectRatioStrategy ratio = new AspectRatioStrategy(AspectRatio.RATIO_4_3, AspectRatioStrategy.FALLBACK_RULE_AUTO);
        ImageAnalysis live = new ImageAnalysis.Builder()
                .setResolutionSelector(new ResolutionSelector.Builder().setAspectRatioStrategy(ratio)
                        .setResolutionStrategy(new ResolutionStrategy(new android.util.Size(1280, 960), ResolutionStrategy.FALLBACK_RULE_CLOSEST_LOWER_THEN_HIGHER)).build())
                .setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST)
                .setOutputImageFormat(ImageAnalysis.OUTPUT_IMAGE_FORMAT_RGBA_8888)
                .setOutputImageRotationEnabled(true)
                .setTargetRotation(Surface.ROTATION_0)
                .build();
        live.setAnalyzer(worker, img -> {
            synchronized (gate) {
                if (last != null) last.close();
                last = img;
            }
        });
        photo = new ImageCapture.Builder()
                .setResolutionSelector(new ResolutionSelector.Builder().setAspectRatioStrategy(ratio)
                        .setResolutionStrategy(ResolutionStrategy.HIGHEST_AVAILABLE_STRATEGY).build())
                .setCaptureMode(ImageCapture.CAPTURE_MODE_MINIMIZE_LATENCY)
                .setJpegQuality(95)
                .setTargetRotation(Surface.ROTATION_0)
                .build();
        owner = new Owner();
        owner.reg.setCurrentState(Lifecycle.State.RESUMED);
        provider.unbindAll();
        camera = provider.bindToLifecycle(owner, front ? CameraSelector.DEFAULT_FRONT_CAMERA : CameraSelector.DEFAULT_BACK_CAMERA, live, photo);
        // obrazovka se neotaci, fotka se ale otoci podle toho, jak je telefon drzeny
        tilt = new OrientationEventListener(a) {
            @Override
            public void onOrientationChanged(int deg) {
                if (deg == ORIENTATION_UNKNOWN) {
                    roll = -1;
                    return;
                }
                roll = (360 - deg) % 360;
                int off = deg % 90;
                if (off > 38 && off < 52) return; // kolem 45 stupnu se poloha neprehazuje
                int t = ((deg + 45) / 90) % 4; // 1 = otoceny doprava
                turn = (4 - t) % 4; // stejne cislovani jako na iPhonu: 1 = doleva
            }
        };
        if (tilt.canDetectOrientation()) tilt.enable();
        startPose(a);
    }

    private final SensorEventListener poseListener = new SensorEventListener() {
        @Override
        public void onSensorChanged(SensorEvent e) {
            float[] r = new float[9];
            if (e.sensor.getType() == Sensor.TYPE_ACCELEROMETER) {
                // bez gyroskopu jen naklon: nahoru je smer zrychleni, zbytek os se dopocita
                float x = e.values[0], y = e.values[1], z = e.values[2], l = (float) Math.sqrt(x * x + y * y + z * z);
                if (l < 1) return;
                float[] old = pose;
                float k = old == null ? 1 : 0.2f; // akcelerometr se chveje
                x = old == null ? x / l : old[6] + (x / l - old[6]) * k;
                y = old == null ? y / l : old[7] + (y / l - old[7]) * k;
                z = old == null ? z / l : old[8] + (z / l - old[8]) * k;
                l = (float) Math.sqrt(x * x + y * y + z * z);
                if (l < 0.01f) return;
                x /= l;
                y /= l;
                z /= l;
                // vychod = osa telefonu, ktera je nejvic vodorovne, kolmo na smer nahoru
                boolean side = Math.abs(x) > 0.8f;
                float ax = side ? 0 : 1, ay = side ? 1 : 0, d = ax * x + ay * y;
                float ex = ax - d * x, ey = ay - d * y, ez = -d * z, el = (float) Math.sqrt(ex * ex + ey * ey + ez * ez);
                ex /= el;
                ey /= el;
                ez /= el;
                r[0] = ex;
                r[1] = ey;
                r[2] = ez;
                r[3] = y * ez - z * ey;
                r[4] = z * ex - x * ez;
                r[5] = x * ey - y * ex;
                r[6] = x;
                r[7] = y;
                r[8] = z;
            } else {
                // nektere telefony posilaji vic hodnot, nez starsi system snese
                float[] v = e.values.length > 4 ? java.util.Arrays.copyOf(e.values, 4) : e.values;
                SensorManager.getRotationMatrixFromVector(r, v);
            }
            pose = r;
        }

        @Override
        public void onAccuracyChanged(Sensor s, int a) {
        }
    };

    private void startPose(Activity a) {
        if (sensors != null) return;
        SensorManager m = (SensorManager) a.getSystemService(Context.SENSOR_SERVICE);
        if (m == null) return;
        // herni poloha nepouziva kompas, zelezo kolem ji nerozhodi
        for (int type : new int[]{Sensor.TYPE_GAME_ROTATION_VECTOR, Sensor.TYPE_ROTATION_VECTOR, Sensor.TYPE_ACCELEROMETER}) {
            Sensor s = m.getDefaultSensor(type);
            if (s == null || !m.registerListener(poseListener, s, SensorManager.SENSOR_DELAY_GAME, main)) continue;
            sensors = m;
            gyro = type != Sensor.TYPE_ACCELEROMETER;
            poseRun++;
            return;
        }
    }

    private void stopPose() {
        if (sensors != null) sensors.unregisterListener(poseListener);
        sensors = null;
        pose = null;
    }

    private Object grab(int maxW) {
        ImageProxy img;
        synchronized (gate) {
            img = last;
            last = null;
        }
        if (img == null) return null;
        try {
            int sw = img.getWidth(), sh = img.getHeight();
            int w = Math.max(2, Math.min(sw, maxW)), h = Math.max(2, Math.round(sh * (float) w / sw));
            ImageProxy.PlaneProxy p = img.getPlanes()[0];
            ByteBuffer b = p.getBuffer();
            int row = p.getRowStride() / 4;
            Bitmap full = Bitmap.createBitmap(row, sh, Bitmap.Config.ARGB_8888);
            b.rewind();
            if (b.remaining() < row * sh * 4) {
                // posledni radek muze byt bez vycpavky
                ByteBuffer c = ByteBuffer.allocateDirect(row * sh * 4);
                c.put(b);
                c.rewind();
                b = c;
            }
            full.copyPixelsFromBuffer(b);
            android.graphics.Matrix m = new android.graphics.Matrix();
            m.setScale(w / (float) sw * (front ? -1 : 1), h / (float) sh);
            Bitmap small = Bitmap.createBitmap(full, 0, 0, sw, sh, m, true);
            byte[] rgba = new byte[small.getWidth() * small.getHeight() * 4];
            small.copyPixelsToBuffer(ByteBuffer.wrap(rgba));
            Map<String, Object> out = new HashMap<>();
            out.put("w", small.getWidth());
            out.put("h", small.getHeight());
            out.put("rgba", rgba);
            out.put("turn", turn);
            if (roll >= 0) out.put("roll", (double) roll);
            float[] r = pose;
            if (r != null) {
                double[] d = new double[9];
                for (int i = 0; i < 9; i++) d[i] = r[i];
                out.put("pose", d);
                out.put("poseRun", poseRun);
                out.put("gyro", gyro);
            }
            if (small != full) small.recycle();
            full.recycle();
            return out;
        } finally {
            img.close();
        }
    }

    private void capture(String path, int flash, MethodChannel.Result result) {
        if (photo == null || path == null) {
            result.error("busy", "Fotoaparát neběží", null);
            return;
        }
        photo.setFlashMode(flash == 2 ? ImageCapture.FLASH_MODE_ON : flash == 1 ? ImageCapture.FLASH_MODE_AUTO : ImageCapture.FLASH_MODE_OFF);
        // 1 = telefon polozeny doleva
        photo.setTargetRotation(turn == 1 ? Surface.ROTATION_90 : turn == 2 ? Surface.ROTATION_180 : turn == 3 ? Surface.ROTATION_270 : Surface.ROTATION_0);
        ImageCapture.Metadata meta = new ImageCapture.Metadata();
        meta.setReversedHorizontal(front);
        photo.takePicture(new ImageCapture.OutputFileOptions.Builder(new File(path)).setMetadata(meta).build(), worker, new ImageCapture.OnImageSavedCallback() {
            @Override
            public void onImageSaved(@NonNull ImageCapture.OutputFileResults r) {
                main.post(() -> result.success(null));
            }

            @Override
            public void onError(@NonNull ImageCaptureException e) {
                android.util.Log.w("MLAB", "fotka: " + e);
                main.post(() -> result.error("busy", "Fotku se nepodařilo uložit", e.toString()));
            }
        });
    }
}
