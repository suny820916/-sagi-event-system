package com.sagi.widget;

import android.app.Activity;
import android.app.role.RoleManager;
import android.content.Context;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.graphics.Color;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.provider.MediaStore;
import android.provider.Settings;
import android.view.MotionEvent;
import android.view.View;
import android.view.Window;
import android.view.WindowInsets;
import android.view.WindowInsetsController;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.TextView;

import java.text.SimpleDateFormat;
import java.time.LocalDate;
import java.util.Date;
import java.util.Locale;

public class MainActivity extends Activity {

    private static final int REQUEST_HOME_ROLE = 941;
    private static final String PREMATCH_URL = "https://sagi-pre-match-p4-r3-test.onrender.com/";
    private static final String N8N_URL = "https://n8n.sagisports.cn";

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
    private int smartIndex = 0;
    private float swipeDownX;
    private float swipeDownY;

    private final Runnable ticker = new Runnable() {
        @Override
        public void run() {
            updateClockAndDate();
            updateSmartIsland();
            handler.postDelayed(this, 1000);
        }
    };

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        setContentView(R.layout.activity_main);

        root = findViewById(R.id.root);
        timeClock = findViewById(R.id.time_clock);
        dateText = findViewById(R.id.date_text);
        smartIsland = findViewById(R.id.smart_island);
        trainingTitle = findViewById(R.id.training_title);
        trainingDetail = findViewById(R.id.training_detail);
        quickPanel = findViewById(R.id.quick_panel);
        ImageView adot = findViewById(R.id.adot);

        trainingIndex = Math.floorMod(LocalDate.now().getDayOfYear(), TRAININGS.length);
        renderTraining();

        adot.setOnClickListener(v -> toggleQuickPanel());
        findViewById(R.id.btn_camera).setOnClickListener(v -> openCamera());
        findViewById(R.id.btn_prematch).setOnClickListener(v -> openUrl(PREMATCH_URL));
        findViewById(R.id.btn_music).setOnClickListener(v -> openMusic());
        findViewById(R.id.btn_n8n).setOnClickListener(v -> openUrl(N8N_URL));
        findViewById(R.id.appsButton).setOnClickListener(v -> openAppDrawer());
        findViewById(R.id.weatherButton).setOnClickListener(v -> openWeather());
        findViewById(R.id.settingsButton).setOnClickListener(v -> startActivity(new Intent(Settings.ACTION_SETTINGS)));
        findViewById(R.id.btn_next).setOnClickListener(v -> {
            trainingIndex = (trainingIndex + 1) % TRAININGS.length;
            renderTraining();
            smartIndex = 2;
            updateSmartIsland();
        });

        enterImmersive();
        updateClockAndDate();
        updateSmartIsland();
        requestHomeRole();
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
    }

    @Override
    public void onBackPressed() {
        if (quickPanel.getVisibility() == View.VISIBLE) {
            hideQuickPanel();
            return;
        }
        // HOME activity: back should not close the launcher.
    }

    @Override
    public boolean dispatchTouchEvent(MotionEvent event) {
        if (root != null) {
            if (event.getActionMasked() == MotionEvent.ACTION_DOWN) {
                swipeDownX = event.getX();
                swipeDownY = event.getY();
            } else if (event.getActionMasked() == MotionEvent.ACTION_UP) {
                float dx = event.getX() - swipeDownX;
                float dy = event.getY() - swipeDownY;
                float minSwipe = dp(90);
                float gestureGuard = dp(135);

                if (swipeDownY < root.getHeight() - gestureGuard
                        && -dy > minSwipe
                        && Math.abs(dy) > Math.abs(dx) * 1.15f) {
                    openAppDrawer();
                    return true;
                }
            }
        }
        return super.dispatchTouchEvent(event);
    }

    private void updateClockAndDate() {
        Date now = new Date();
        timeClock.setText(new SimpleDateFormat("HH:mm", Locale.CHINA).format(now));
        dateText.setText("TODAY · " + new SimpleDateFormat("M月d日 · E", Locale.CHINA).format(now));
    }

    private void updateSmartIsland() {
        long slot = System.currentTimeMillis() / 6000L;
        int next = (int) (slot % 4);
        if (next != smartIndex && smartIndex != 2) {
            smartIndex = next;
        }

        String text;
        switch (smartIndex) {
            case 0:
                text = "SAGI HOME · READY";
                break;
            case 1:
                text = "BATTERY · " + getBatteryPercent() + "%";
                break;
            case 2:
                text = "TRAINING · " + TRAININGS[trainingIndex][0];
                if ((System.currentTimeMillis() / 6000L) % 4 != 2) smartIndex = 3;
                break;
            default:
                text = "TODAY · " + new SimpleDateFormat("M月d日", Locale.CHINA).format(new Date());
                break;
        }

        if (!text.contentEquals(smartIsland.getText())) {
            smartIsland.animate().alpha(0.35f).setDuration(120).withEndAction(() -> {
                smartIsland.setText(text);
                smartIsland.animate().alpha(1f).setDuration(220).start();
            }).start();
        }
    }

    private int getBatteryPercent() {
        Intent battery = registerReceiver(null, new android.content.IntentFilter(Intent.ACTION_BATTERY_CHANGED));
        if (battery == null) return 0;
        int level = battery.getIntExtra(android.os.BatteryManager.EXTRA_LEVEL, -1);
        int scale = battery.getIntExtra(android.os.BatteryManager.EXTRA_SCALE, 100);
        return scale > 0 ? Math.round(level * 100f / scale) : 0;
    }

    private void renderTraining() {
        trainingTitle.setText(TRAININGS[trainingIndex][0]);
        trainingDetail.setText(TRAININGS[trainingIndex][1]);
    }

    private void toggleQuickPanel() {
        if (quickPanel.getVisibility() == View.VISIBLE) {
            hideQuickPanel();
        } else {
            quickPanel.setVisibility(View.VISIBLE);
            quickPanel.setAlpha(0f);
            quickPanel.setScaleX(0.92f);
            quickPanel.setScaleY(0.92f);
            quickPanel.animate().alpha(1f).scaleX(1f).scaleY(1f).setDuration(220).start();
        }
    }

    private void hideQuickPanel() {
        quickPanel.animate().alpha(0f).scaleX(0.94f).scaleY(0.94f).setDuration(150)
                .withEndAction(() -> quickPanel.setVisibility(View.GONE)).start();
    }

    private void openAppDrawer() {
        startActivity(new Intent(this, AppDrawerActivity.class));
    }

    private void openCamera() {
        try {
            Intent intent = new Intent(MediaStore.INTENT_ACTION_STILL_IMAGE_CAMERA);
            startActivity(intent);
        } catch (Exception first) {
            try {
                startActivity(new Intent(MediaStore.ACTION_IMAGE_CAPTURE));
            } catch (Exception ignored) {
            }
        }
    }

    private void openMusic() {
        PackageManager pm = getPackageManager();
        Intent spotify = pm.getLaunchIntentForPackage("com.spotify.music");
        if (spotify != null) {
            startActivity(spotify);
            return;
        }
        try {
            Intent music = Intent.makeMainSelectorActivity(Intent.ACTION_MAIN, Intent.CATEGORY_APP_MUSIC);
            startActivity(music);
        } catch (Exception ignored) {
        }
    }

    private void openWeather() {
        String[] packages = {"com.coloros.weather2", "com.oplus.weather", "com.coloros.weather"};
        PackageManager pm = getPackageManager();
        for (String pkg : packages) {
            Intent launch = pm.getLaunchIntentForPackage(pkg);
            if (launch != null) {
                startActivity(launch);
                return;
            }
        }
        try {
            startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse("https://www.google.com/search?q=weather")));
        } catch (Exception ignored) {
        }
    }

    private void openUrl(String url) {
        try {
            startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse(url)));
        } catch (Exception ignored) {
        }
    }

    private void requestHomeRole() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            RoleManager roleManager = (RoleManager) getSystemService(Context.ROLE_SERVICE);
            if (roleManager != null
                    && roleManager.isRoleAvailable(RoleManager.ROLE_HOME)
                    && !roleManager.isRoleHeld(RoleManager.ROLE_HOME)) {
                startActivityForResult(roleManager.createRequestRoleIntent(RoleManager.ROLE_HOME), REQUEST_HOME_ROLE);
            }
        }
    }

    private void enterImmersive() {
        Window window = getWindow();
        window.setStatusBarColor(Color.TRANSPARENT);
        window.setNavigationBarColor(Color.TRANSPARENT);

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            window.setDecorFitsSystemWindows(false);
            WindowInsetsController controller = window.getInsetsController();
            if (controller != null) {
                controller.hide(WindowInsets.Type.statusBars());
                controller.setSystemBarsBehavior(WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE);
            }
        } else {
            window.getDecorView().setSystemUiVisibility(
                    View.SYSTEM_UI_FLAG_LAYOUT_STABLE
                            | View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
                            | View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
                            | View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
            );
        }
    }

    private int dp(int value) {
        return Math.round(value * getResources().getDisplayMetrics().density);
    }
}
