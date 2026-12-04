#!/bin/bash
set -e

mkdir -p app/src/main/java/com/translator/pro

cat << 'EOF' > gradle.properties
org.gradle.jvmargs=-Xmx2048m -Dfile.encoding=UTF-8
android.useAndroidX=true
android.nonTransitiveRClass=true
EOF

cat << 'EOF' > settings.gradle
pluginManagement {
    repositories { google(); mavenCentral(); gradlePluginPortal() }
}
dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories { google(); mavenCentral() }
}
rootProject.name = "TranslatorPro"
include ':app'
EOF

cat << 'EOF' > build.gradle
plugins { id 'com.android.application' version '8.2.0' apply false }
EOF

cat << 'EOF' > app/build.gradle
plugins { id 'com.android.application' }
android {
    namespace 'com.translator.pro'
    compileSdk 34
    defaultConfig {
        applicationId "com.translator.pro"
        minSdk 29
        targetSdk 34
        versionCode 1
        versionName "2.0"
    }
    compileOptions {
        sourceCompatibility JavaVersion.VERSION_17
        targetCompatibility JavaVersion.VERSION_17
    }
}
dependencies {
    implementation 'androidx.appcompat:appcompat:1.6.1'
    implementation 'com.google.android.material:material:1.11.0'
    implementation 'com.google.mlkit:text-recognition:16.0.0'
    implementation 'com.google.mlkit:text-recognition-chinese:16.0.0'
    implementation 'com.google.mlkit:text-recognition-japanese:16.0.0'
    implementation 'com.google.mlkit:text-recognition-korean:16.0.0'
    implementation 'com.google.mlkit:language-id:17.0.5'
    implementation 'com.google.mlkit:translate:17.0.2'
}
EOF

cat << 'EOF' > app/src/main/AndroidManifest.xml
<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <uses-permission android:name="android.permission.INTERNET" />
    <uses-permission android:name="android.permission.RECORD_AUDIO" />
    <uses-permission android:name="android.permission.SYSTEM_ALERT_WINDOW" />
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE" />
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE_MEDIA_PROJECTION" />
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE_MICROPHONE" />

    <application
        android:label="Dịch Toàn Màn Hình &amp; Phụ Đề"
        android:theme="@style/Theme.Material3.DayNight">
        <activity android:name=".MainActivity" android:exported="true">
            <intent-filter>
                <action android:name="android.intent.action.MAIN" />
                <category android:name="android.intent.category.LAUNCHER" />
            </intent-filter>
        </activity>
        <service
            android:name=".OverlayService"
            android:enabled="true"
            android:exported="false"
            android:foregroundServiceType="mediaProjection|microphone" />
    </application>
</manifest>
EOF

cat << 'EOF' > app/src/main/java/com/translator/pro/MainActivity.java
package com.translator.pro;

import android.Manifest;
import android.app.Activity;
import android.content.Context;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.graphics.Color;
import android.media.projection.MediaProjectionManager;
import android.net.Uri;
import android.os.Bundle;
import android.provider.Settings;
import android.view.Gravity;
import android.widget.Button;
import android.widget.LinearLayout;
import android.widget.TextView;
import android.widget.Toast;
import androidx.activity.result.ActivityResultLauncher;
import androidx.activity.result.contract.ActivityResultContracts;
import androidx.appcompat.app.AppCompatActivity;
import androidx.core.app.ActivityCompat;
import androidx.core.content.ContextCompat;

public class MainActivity extends AppCompatActivity {
    private MediaProjectionManager mediaManager;

    private final ActivityResultLauncher<Intent> captureLauncher = registerForActivityResult(
        new ActivityResultContracts.StartActivityForResult(),
        result -> {
            if (result.getResultCode() == Activity.RESULT_OK && result.getData() != null) {
                Intent service = new Intent(this, OverlayService.class);
                service.putExtra("CODE", result.getResultCode());
                service.putExtra("DATA", result.getData());
                ContextCompat.startForegroundService(this, service);
                moveTaskToBack(true);
            } else {
                Toast.makeText(this, "Bạn cần cấp quyền để dịch màn hình & âm thanh!", Toast.LENGTH_SHORT).show();
            }
        }
    );

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        LinearLayout root = new LinearLayout(this);
        root.setOrientation(LinearLayout.VERTICAL);
        root.setGravity(Gravity.CENTER);
        root.setPadding(60, 60, 60, 60);

        TextView title = new TextView(this);
        title.setText("Dịch Màn Hình & Phụ Đề Tự Động");
        title.setTextSize(22f);
        title.setGravity(Gravity.CENTER);
        title.setPadding(0, 0, 0, 40);

        Button btnLaunch = new Button(this);
        btnLaunch.setText("BẮT ĐẦU SỬ DỤNG");
        btnLaunch.setBackgroundColor(Color.parseColor("#1976D2"));
        btnLaunch.setTextColor(Color.WHITE);
        btnLaunch.setOnClickListener(v -> startFlow());

        root.addView(title);
        root.addView(btnLaunch);
        setContentView(root);
        mediaManager = (MediaProjectionManager) getSystemService(Context.MEDIA_PROJECTION_SERVICE);
    }

    private void startFlow() {
        if (!Settings.canDrawOverlays(this)) {
            startActivity(new Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:" + getPackageName())));
            Toast.makeText(this, "Hãy bật quyền Hiển thị trên ứng dụng khác", Toast.LENGTH_LONG).show();
            return;
        }
        if (ContextCompat.checkSelfPermission(this, Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
            ActivityCompat.requestPermissions(this, new String[]{Manifest.permission.RECORD_AUDIO}, 100);
            return;
        }
        captureLauncher.launch(mediaManager.createScreenCaptureIntent());
    }
}
EOF

cat << 'EOF' > app/src/main/java/com/translator/pro/OverlayService.java
package com.translator.pro;

import android.annotation.SuppressLint;
import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.Service;
import android.content.Context;
import android.content.Intent;
import android.graphics.Bitmap;
import android.graphics.Color;
import android.graphics.PixelFormat;
import android.hardware.display.DisplayManager;
import android.hardware.display.VirtualDisplay;
import android.media.AudioAttributes;
import android.media.AudioFormat;
import android.media.AudioPlaybackCaptureConfiguration;
import android.media.AudioRecord;
import android.media.Image;
import android.media.ImageReader;
import android.media.projection.MediaProjection;
import android.media.projection.MediaProjectionManager;
import android.os.Bundle;
import android.os.Handler;
import android.os.IBinder;
import android.os.Looper;
import android.speech.RecognitionListener;
import android.speech.RecognizerIntent;
import android.speech.SpeechRecognizer;
import android.util.DisplayMetrics;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.WindowManager;
import android.widget.Button;
import android.widget.LinearLayout;
import android.widget.TextView;
import androidx.core.app.NotificationCompat;
import com.google.mlkit.nl.languageid.LanguageIdentification;
import com.google.mlkit.nl.translate.TranslateLanguage;
import com.google.mlkit.nl.translate.Translation;
import com.google.mlkit.nl.translate.Translator;
import com.google.mlkit.nl.translate.TranslatorOptions;
import com.google.mlkit.vision.common.InputImage;
import com.google.mlkit.vision.text.TextRecognition;
import com.google.mlkit.vision.text.latin.TextRecognizerOptions;
import java.nio.ByteBuffer;
import java.util.ArrayList;
import java.util.Locale;

public class OverlayService extends Service {
    private WindowManager wm;
    private LinearLayout controlBar;
    private TextView subBox;
    private MediaProjection projection;
    private AudioRecord audioRecord;
    private SpeechRecognizer recognizer;
    private boolean isSubActive = false;
    private String targetLang;

    @Override
    public void onCreate() {
        super.onCreate();
        String sysLang = Locale.getDefault().getLanguage();
        targetLang = TranslateLanguage.fromLanguageTag(sysLang);
        if (targetLang == null) targetLang = TranslateLanguage.VIETNAMESE;

        NotificationChannel ch = new NotificationChannel("PRO_TRANS", "Dịch Nổi", NotificationManager.IMPORTANCE_LOW);
        getSystemService(NotificationManager.class).createNotificationChannel(ch);
        Notification notif = new NotificationCompat.Builder(this, "PRO_TRANS")
            .setContentTitle("Công cụ Dịch & Phụ đề đang bật")
            .setSmallIcon(android.R.drawable.ic_dialog_info)
            .build();
        startForeground(1, notif);
        initOverlays();
    }

    @Override
    public int onStartCommand(Intent intent, int flags, int startId) {
        if (intent != null && intent.hasExtra("DATA")) {
            int code = intent.getIntExtra("CODE", -1);
            Intent data = intent.getParcelableExtra("DATA");
            MediaProjectionManager mgr = (MediaProjectionManager) getSystemService(Context.MEDIA_PROJECTION_SERVICE);
            projection = mgr.getMediaProjection(code, data);
        }
        return START_STICKY;
    }

    @SuppressLint("ClickableViewAccessibility")
    private void initOverlays() {
        wm = (WindowManager) getSystemService(WINDOW_SERVICE);

        subBox = new TextView(this);
        subBox.setBackgroundColor(Color.parseColor("#CC000000"));
        subBox.setTextColor(Color.YELLOW);
        subBox.setTextSize(16f);
        subBox.setPadding(32, 24, 32, 24);
        subBox.setText("Chạm 'Dịch Màn Hình' hoặc 'Phụ Đề'");

        WindowManager.LayoutParams subParams = new WindowManager.LayoutParams(
            WindowManager.LayoutParams.MATCH_PARENT, WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE | WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE,
            PixelFormat.TRANSLUCENT);
        subParams.gravity = Gravity.BOTTOM;
        subParams.y = 120;
        wm.addView(subBox, subParams);

        controlBar = new LinearLayout(this);
        controlBar.setOrientation(LinearLayout.VERTICAL);
        controlBar.setBackgroundColor(Color.parseColor("#DD1E1E1E"));
        controlBar.setPadding(12, 12, 12, 12);

        Button btnScreen = new Button(this);
        btnScreen.setText("Dịch Màn Hình");
        btnScreen.setTextSize(12f);
        btnScreen.setOnClickListener(v -> captureScreen());

        Button btnSub = new Button(this);
        btnSub.setText("Bật Phụ Đề");
        btnSub.setTextSize(12f);
        btnSub.setOnClickListener(v -> {
            if (!isSubActive) {
                btnSub.setText("Tắt Phụ Đề");
                startAudioSub();
            } else {
                btnSub.setText("Bật Phụ Đề");
                stopAudioSub();
            }
        });

        Button btnClose = new Button(this);
        btnClose.setText("Thoát");
        btnClose.setTextSize(12f);
        btnClose.setOnClickListener(v -> stopSelf());

        controlBar.addView(btnScreen);
        controlBar.addView(btnSub);
        controlBar.addView(btnClose);

        WindowManager.LayoutParams ctrlParams = new WindowManager.LayoutParams(
            WindowManager.LayoutParams.WRAP_CONTENT, WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE,
            PixelFormat.TRANSLUCENT);
        ctrlParams.gravity = Gravity.TOP | Gravity.END;
        ctrlParams.y = 250;

        controlBar.setOnTouchListener((v, event) -> {
            if (event.getAction() == MotionEvent.ACTION_MOVE) {
                ctrlParams.y = (int) event.getRawY() - 100;
                wm.updateViewLayout(controlBar, ctrlParams);
            }
            return false;
        });

        wm.addView(controlBar, ctrlParams);
    }

    private void captureScreen() {
        if (projection == null) return;
        showSub("Đang quét văn bản màn hình...");
        DisplayMetrics metrics = new DisplayMetrics();
        wm.getDefaultDisplay().getRealMetrics(metrics);
        int w = metrics.widthPixels, h = metrics.heightPixels, d = metrics.densityDpi;

        ImageReader reader = ImageReader.newInstance(w, h, PixelFormat.RGBA_8888, 2);
        VirtualDisplay vd = projection.createVirtualDisplay("Cap", w, h, d,
            DisplayManager.VIRTUAL_DISPLAY_FLAG_AUTO_MIRROR, reader.getSurface(), null, null);

        new Handler(Looper.getMainLooper()).postDelayed(() -> {
            Image img = reader.acquireLatestImage();
            if (img != null) {
                Image.Plane[] planes = img.getPlanes();
                ByteBuffer buf = planes[0].getBuffer();
                int pStride = planes[0].getPixelStride();
                int rStride = planes[0].getRowStride();
                Bitmap bmp = Bitmap.createBitmap(w + (rStride - pStride * w) / pStride, h, Bitmap.Config.ARGB_8888);
                bmp.copyPixelsFromBuffer(buf);
                img.close();

                TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
                    .process(InputImage.fromBitmap(bmp, 0))
                    .addOnSuccessListener(res -> {
                        String txt = res.getText();
                        if (txt.isEmpty()) showSub("Không thấy chữ trên màn hình.");
                        else autoTranslate(txt);
                    });
            }
            vd.release();
        }, 350);
    }

    @SuppressLint("MissingPermission")
    private void startAudioSub() {
        if (projection == null) return;
        isSubActive = true;
        showSub("Đang nghe âm thanh hệ thống...");
        AudioPlaybackCaptureConfiguration cfg = new AudioPlaybackCaptureConfiguration.Builder(projection)
            .addMatchingUsage(AudioAttributes.USAGE_MEDIA)
            .addMatchingUsage(AudioAttributes.USAGE_GAME)
            .build();
        audioRecord = new AudioRecord.Builder()
            .setAudioFormat(new AudioFormat.Builder()
                .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                .setSampleRate(16000)
                .setChannelMask(AudioFormat.CHANNEL_IN_MONO).build())
            .setAudioPlaybackCaptureConfig(cfg).build();
        audioRecord.startRecording();
        listenLoop();
    }

    private void listenLoop() {
        new Handler(Looper.getMainLooper()).post(() -> {
            if (!isSubActive) return;
            recognizer = SpeechRecognizer.createSpeechRecognizer(this);
            Intent i = new Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH);
            i.putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM);
            i.putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true);
            recognizer.setRecognitionListener(new RecognitionListener() {
                @Override public void onReadyForSpeech(Bundle p) {}
                @Override public void onBeginningOfSpeech() {}
                @Override public void onRmsChanged(float r) {}
                @Override public void onBufferReceived(byte[] b) {}
                @Override public void onEndOfSpeech() {}
                @Override public void onError(int e) { if (isSubActive) listenLoop(); }
                @Override public void onResults(Bundle r) {
                    ArrayList<String> list = r.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION);
                    if (list != null && !list.isEmpty()) autoTranslate(list.get(0));
                    if (isSubActive) listenLoop();
                }
                @Override public void onPartialResults(Bundle r) {
                    ArrayList<String> list = r.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION);
                    if (list != null && !list.isEmpty()) autoTranslate(list.get(0));
                }
                @Override public void onEvent(int t, Bundle p) {}
            });
            recognizer.startListening(i);
        });
    }

    private void stopAudioSub() {
        isSubActive = false;
        if (audioRecord != null) { audioRecord.stop(); audioRecord.release(); }
        if (recognizer != null) recognizer.destroy();
        showSub("Đã tắt phụ đề tự động.");
    }

    private void autoTranslate(String text) {
        LanguageIdentification.getClient().identifyLanguage(text).addOnSuccessListener(lang -> {
            String src = TranslateLanguage.fromLanguageTag(lang);
            if (src == null || src.equals(targetLang) || lang.equals("und")) {
                showSub(text);
                return;
            }
            TranslatorOptions opt = new TranslatorOptions.Builder()
                .setSourceLanguage(src).setTargetLanguage(targetLang).build();
            Translator tr = Translation.getClient(opt);
            tr.downloadModelIfNeeded().addOnSuccessListener(v ->
                tr.translate(text).addOnSuccessListener(this::showSub)
            ).addOnFailureListener(e -> showSub("Đang tải từ điển (" + lang + ")..."));
        });
    }

    private void showSub(String msg) {
        new Handler(Looper.getMainLooper()).post(() -> subBox.setText(msg));
    }

    @Override
    public void onDestroy() {
        super.onDestroy();
        stopAudioSub();
        if (wm != null) {
            if (controlBar != null) wm.removeView(controlBar);
            if (subBox != null) wm.removeView(subBox);
        }
        if (projection != null) projection.stop();
    }

    @Override
    public IBinder onBind(Intent intent) { return null; }
}
EOF

yes | $ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager --licenses || true
gradle wrapper --gradle-version 8.2
chmod +x gradlew
./gradlew assembleDebug --no-daemon
