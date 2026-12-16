package com.sagi.widget;

import android.app.Activity;
import android.app.role.RoleManager;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.content.pm.PackageManager;
import android.graphics.Color;
import android.net.Uri;
import android.os.BatteryManager;
import android.os.Build;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.provider.MediaStore;
import android.provider.Settings;
import android.view.MotionEvent;
import android.view.View;
import android.view.Window;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.TextView;

import java.text.SimpleDateFormat;
import java.util.Date;
import java.util.Locale;

public class MainActivity extends Activity {

    private static final int REQUEST_HOME_ROLE = 941;
    private static final String PREMATCH_URL = "https://sagi-pre-match-p4-r3-test.onrender.com/";
    private static final String N8N_URL = "https://n8n.sagisports.cn/";

    private static final String[][] TRAININGS = {
            {"6 × 20 秒快速碎步", "前脚掌轻触地 · 20秒做 + 20秒休 · 5组"},
            {"5 × 30 秒侧向移动", "低重心横移 · 30秒做 + 30秒休 · 5组"},
            {"6 × 10 秒启动冲刺", "原地启动 · 10秒快 + 40秒恢复 · 6组"},
            {"4 × 30 秒影子防守", "后退 + 侧移 + 前压 · 30秒做 + 30秒休"},
            {"4 × 12 次弹力带侧步", "小型弹力带可选 · 左右各12步 · 4组"},
            {"4 × 8 次单腿提膝", "左右各8次 · 控制落地 · 4组"},
            {"3 × 45 秒核心稳定", "平板支撑或死虫 · 45秒做 + 30秒休"}
    };

    private final Handler handler = new Handler(Looper.getMainLooper());

    private TextView timeClock;
    private TextView dateText;
    private TextView smartIsland;
    private TextView trainingTitle;
    private TextView trainingDetail;
    private LinearLayout quickPanel;
    private View root;

    private int trainingIndex;
    private int smartOverrideTicks = 0;
    private float swipeDownX;
    private float swipeDownY;
    private boolean swipeConsumed;

    private final Runnable ticker = new Runnable() {
        @Override
        public void run() {
            updateClockAndDate();
            updateSmartIsland();
            handler.postDelayed(this, 1000L);
        }
    };

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        setContentView(R.layout.activity_main);

        root = findViewById(R.id.root);
        timeClock = findViewById(R.id.timeClock);
        dateText = findViewById(R.id.dateText);
        smartIsland = findViewById(R.id.smartIsland);
        trainingTitle = findViewById(R.id.trainingTitle);
        trainingDetail = findViewById(R.id.trainingDetail);
        quickPanel = findViewById(R.id.quickPanel);
        ImageView adot = findViewById(R.id.adot);

        long day = System.currentTimeMillis() / 86400000L;
        trainingIndex = (int) (day % TRAININGS.length);

        renderTraining();
        updateClockAndDate();
        updateSmartIsland();

        adot.setOnClickListener(v -> toggleQuickPanel());
        smartIsland.setOnClickListener(v -> openSearch());
        findViewById(R.id.cameraButton).setOnClickListener(v -> openCamera());
        findViewById(R.id.preMatchButton).setOnClickListener(v -> openUrl(PREMATCH_URL));
        findViewById(R.id.musicButton).setOnClickListener(v -> openMusic());
        findViewById(R.id.n8nButton).setOnClickListener(v -> openUrl(N8N_URL));
        findViewById(R.id.appsButton).setOnClickListener(v -> openAppDrawer());
        findViewById(R.id.weatherButton).setOnClickListener(v -> openWeather());
        findViewById(R.id.settingsButton).setOnClickListener(v ->
                startActivity(new Intent(Settings.ACTION_SETTINGS)));

        findViewById(R.id.nextTraining).setOnClickListener(v -> nextTraining());
        findViewById(R.id.trainingCard).setOnClickListener(v -> nextTraining());

        enterImmersive();
        if (!isHomeRoleHeld()) {
            root.postDelayed(this::requestHomeRole, 700L);
        }
    }

    @Override
    protected void onStart() {
        super.onStart();
        handler.removeCallbacks(ticker);
        handler.post(ticker);
    }

    @Override
    protected void onStop() {
        super.onStop();
        handler.removeCallbacks(ticker);
    }

    @Override
    protected void onResume() {
        super.onResume();
        enterImmersive();
        updateClockAndDate();
        updateSmartIsland();
    }

    @Override
    protected void onNewIntent(Intent intent) {
        super.onNewIntent(intent);
        setIntent(intent);
        enterImmersive();
        hideQuickPanel(false);
        updateClockAndDate();
    }

    @Override
    public void onBackPressed() {
        if (quickPanel != null && quickPanel.getVisibility() == View.VISIBLE) {
            hideQuickPanel(true);
        }
    }

    @Override
    public boolean dispatchTouchEvent(MotionEvent event) {
        final float density = getResources().getDisplayMetrics().density;
        final float minSwipe = 100f * density;
        final float maxHorizontal = 150f * density;
        final float systemGestureGuard = 132f * density;
        final float screenHeight = getResources().getDisplayMetrics().heightPixels;

        switch (event.getActionMasked()) {
            case MotionEvent.ACTION_DOWN:
                swipeDownX = event.getX();
                swipeDownY = event.getY();
                swipeConsumed = false;
                break;

            case MotionEvent.ACTION_MOVE:
                if (!swipeConsumed) {
                    float dx = event.getX() - swipeDownX;
                    float dy = event.getY() - swipeDownY;

                    if (swipeDownY < screenHeight - systemGestureGuard
                            && dy < -minSwipe
                            && Math.abs(dx) < maxHorizontal) {
                        swipeConsumed = true;
                        openAppDrawer();
                        return true;
                    }
                }
                break;

            case MotionEvent.ACTION_UP:
            case MotionEvent.ACTION_CANCEL:
                if (swipeConsumed) return true;
                break;
        }

        return super.dispatchTouchEvent(event);
    }

    @Override
    public void onWindowFocusChanged(boolean hasFocus) {
        super.onWindowFocusChanged(hasFocus);
        if (hasFocus) enterImmersive();
    }

    private void updateClockAndDate() {
        Date now = new Date();
        timeClock.setText(new SimpleDateFormat("HH:mm", Locale.CHINA).format(now));
        dateText.setText("TODAY · " + new SimpleDateFormat("M月d日 · E", Locale.CHINA).format(now));
    }

    private void updateSmartIsland() {
        final String text;

        if (smartOverrideTicks > 0) {
            smartOverrideTicks--;
            text = "TRAINING · " + TRAININGS[trainingIndex][0];
        } else {
            int slot = (int) ((System.currentTimeMillis() / 6000L) % 4L);
            switch (slot) {
                case 0:
                    text = "SAGI HOME · READY";
                    break;
                case 1:
                    text = "BATTERY · " + getBatteryPercent() + "%";
                    break;
                case 2:
                    text = "TODAY · " + new SimpleDateFormat("M月d日", Locale.CHINA).format(new Date());
                    break;
                default:
                    text = "TRAINING · " + TRAININGS[trainingIndex][0];
                    break;
            }
        }

        if (!text.contentEquals(smartIsland.getText())) {
            smartIsland.animate().cancel();
            smartIsland.animate().alpha(0.38f).setDuration(110L).withEndAction(() -> {
                smartIsland.setText(text);
                smartIsland.animate().alpha(1f).setDuration(190L).start();
            }).start();
        }
    }

    private int getBatteryPercent() {
        Intent battery = registerReceiver(null, new IntentFilter(Intent.ACTION_BATTERY_CHANGED));
        if (battery == null) return 0;

        int level = battery.getIntExtra(BatteryManager.EXTRA_LEVEL, -1);
        int scale = battery.getIntExtra(BatteryManager.EXTRA_SCALE, 100);
        return scale > 0 ? Math.round(level * 100f / scale) : 0;
    }

    private void nextTraining() {
        trainingIndex = (trainingIndex + 1) % TRAININGS.length;
        renderTraining();
        smartOverrideTicks = 4;
        updateSmartIsland();
    }

    private void renderTraining() {
        trainingTitle.setText(TRAININGS[trainingIndex][0]);
        trainingDetail.setText(TRAININGS[trainingIndex][1]);
    }

    private void toggleQuickPanel() {
        if (quickPanel.getVisibility() == View.VISIBLE) {
            hideQuickPanel(true);
            return;
        }

        quickPanel.setVisibility(View.VISIBLE);
        quickPanel.setAlpha(0f);
        quickPanel.setScaleX(0.94f);
        quickPanel.setScaleY(0.94f);
        quickPanel.animate()
                .alpha(1f)
                .scaleX(1f)
                .scaleY(1f)
                .setDuration(190L)
                .start();
    }

    private void hideQuickPanel(boolean animate) {
        if (quickPanel == null || quickPanel.getVisibility() != View.VISIBLE) return;

        if (!animate) {
            quickPanel.setVisibility(View.GONE);
            quickPanel.setAlpha(1f);
            quickPanel.setScaleX(1f);
            quickPanel.setScaleY(1f);
            return;
        }

        quickPanel.animate()
                .alpha(0f)
                .scaleX(0.95f)
                .scaleY(0.95f)
                .setDuration(130L)
                .withEndAction(() -> quickPanel.setVisibility(View.GONE))
                .start();
    }

    private boolean isHomeRoleHeld() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            RoleManager rm = (RoleManager) getSystemService(Context.ROLE_SERVICE);
            return rm != null
                    && rm.isRoleAvailable(RoleManager.ROLE_HOME)
                    && rm.isRoleHeld(RoleManager.ROLE_HOME);
        }

        Intent homeIntent = new Intent(Intent.ACTION_MAIN);
        homeIntent.addCategory(Intent.CATEGORY_HOME);
        if (getPackageManager().resolveActivity(homeIntent, 0) == null) return false;
        String pkg = getPackageManager().resolveActivity(homeIntent, 0).activityInfo.packageName;
        return getPackageName().equals(pkg);
    }

    private void requestHomeRole() {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                RoleManager rm = (RoleManager) getSystemService(Context.ROLE_SERVICE);
                if (rm != null
                        && rm.isRoleAvailable(RoleManager.ROLE_HOME)
                        && !rm.isRoleHeld(RoleManager.ROLE_HOME)) {
                    startActivityForResult(
                            rm.createRequestRoleIntent(RoleManager.ROLE_HOME),
                            REQUEST_HOME_ROLE
                    );
                    return;
                }
            }
            startActivity(new Intent(Settings.ACTION_HOME_SETTINGS));
        } catch (Exception ignored) {
        }
    }

    @SuppressWarnings("deprecation")
    private void enterImmersive() {
        Window window = getWindow();
        window.setStatusBarColor(Color.TRANSPARENT);
        window.setNavigationBarColor(Color.TRANSPARENT);

        // Keep the ColorOS navigation gesture area visible and owned by the system.
        window.getDecorView().setSystemUiVisibility(
                View.SYSTEM_UI_FLAG_FULLSCREEN
                        | View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
                        | View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
                        | View.SYSTEM_UI_FLAG_LAYOUT_STABLE
        );
    }

    private void openSearch() {
        try {
            hideQuickPanel(false);
            startActivity(new Intent(this, SearchActivity.class));
            overridePendingTransition(android.R.anim.fade_in, android.R.anim.fade_out);
        } catch (Exception ignored) {
        }
    }

    private void openAppDrawer() {
        try {
            startActivity(new Intent(this, AppDrawerActivity.class));
        } catch (Exception ignored) {
        }
    }

    private void openCamera() {
        try {
            startActivity(new Intent(MediaStore.INTENT_ACTION_STILL_IMAGE_CAMERA));
        } catch (Exception first) {
            try {
                startActivity(new Intent(MediaStore.ACTION_IMAGE_CAPTURE));
            } catch (Exception ignored) {
            }
        }
    }

    private void openMusic() {
        try {
            PackageManager pm = getPackageManager();
            Intent spotify = pm.getLaunchIntentForPackage("com.spotify.music");
            if (spotify != null) {
                startActivity(spotify);
                return;
            }

            Intent selector = Intent.makeMainSelectorActivity(
                    Intent.ACTION_MAIN,
                    Intent.CATEGORY_APP_MUSIC
            );
            startActivity(selector);
        } catch (Exception ignored) {
        }
    }

    private void openWeather() {
        String[] packages = {
                "com.coloros.weather2",
                "com.oplus.weather",
                "com.coloros.weather"
        };

        PackageManager pm = getPackageManager();
        for (String pkg : packages) {
            try {
                Intent launch = pm.getLaunchIntentForPackage(pkg);
                if (launch != null) {
                    startActivity(launch);
                    return;
                }
            } catch (Exception ignored) {
            }
        }

        try {
            startActivity(new Intent(
                    Intent.ACTION_VIEW,
                    Uri.parse("https://www.google.com/search?q=weather")
            ));
        } catch (Exception ignored) {
        }
    }

    private void openUrl(String url) {
        try {
            startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse(url)));
        } catch (Exception ignored) {
        }
    }
}
