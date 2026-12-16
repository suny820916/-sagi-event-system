package com.sagi.widget;

import android.app.Activity;
import android.app.SearchManager;
import android.content.ComponentName;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.content.pm.ResolveInfo;
import android.graphics.Color;
import android.graphics.Typeface;
import android.graphics.drawable.Drawable;
import android.graphics.drawable.GradientDrawable;
import android.net.Uri;
import android.os.Bundle;
import android.provider.MediaStore;
import android.provider.Settings;
import android.text.Editable;
import android.text.InputType;
import android.text.TextWatcher;
import android.view.Gravity;
import android.view.KeyEvent;
import android.view.View;
import android.view.ViewGroup;
import android.view.WindowManager;
import android.view.inputmethod.EditorInfo;
import android.view.inputmethod.InputMethodManager;
import android.widget.EditText;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;

import java.text.Collator;
import java.util.ArrayList;
import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;

public class SearchActivity extends Activity {
    private static final String PREMATCH_URL = "https://sagi-pre-match-p4-r3-test.onrender.com/";
    private static final String N8N_URL = "https://n8n.sagisports.cn/";

    private final List<AppEntry> allApps = new ArrayList<>();
    private LinearLayout results;
    private EditText input;
    private int white;
    private int muted;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_SHOW_WALLPAPER);
        enterImmersive();

        white = Color.rgb(248, 248, 246);
        muted = Color.argb(160, 255, 255, 255);

        LinearLayout root = new LinearLayout(this);
        root.setOrientation(LinearLayout.VERTICAL);
        root.setPadding(dp(22), dp(42), dp(22), dp(28));
        root.setBackgroundColor(Color.argb(215, 5, 6, 8));

        LinearLayout top = new LinearLayout(this);
        top.setOrientation(LinearLayout.HORIZONTAL);
        top.setGravity(Gravity.CENTER_VERTICAL);

        LinearLayout titleBox = new LinearLayout(this);
        titleBox.setOrientation(LinearLayout.VERTICAL);

        TextView title = text("SAGI SEARCH", 19, white, true);
        title.setLetterSpacing(0.08f);
        titleBox.addView(title);

        TextView subtitle = text("应用 · SAGI · 计算 · 网页", 10, muted, false);
        subtitle.setLetterSpacing(0.06f);
        LinearLayout.LayoutParams subP = new LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT);
        subP.topMargin = dp(3);
        titleBox.addView(subtitle, subP);

        top.addView(titleBox, new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f));

        TextView close = text("×", 27, white, false);
        close.setGravity(Gravity.CENTER);
        close.setBackground(roundBg(Color.argb(28,255,255,255), 22, Color.argb(28,255,255,255)));
        close.setOnClickListener(v -> finishSearch());
        top.addView(close, new LinearLayout.LayoutParams(dp(44), dp(44)));

        root.addView(top, new LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT));

        input = new EditText(this);
        input.setSingleLine(true);
        input.setTextColor(white);
        input.setHintTextColor(Color.argb(115,255,255,255));
        input.setHint("搜索应用、SAGI、算式或网页");
        input.setTextSize(16);
        input.setTypeface(Typeface.create("sans-serif-rounded", Typeface.NORMAL));
        input.setPadding(dp(18), 0, dp(18), 0);
        input.setInputType(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS);
        input.setImeOptions(EditorInfo.IME_ACTION_SEARCH);
        input.setBackground(roundBg(Color.argb(42,255,255,255), 26, Color.argb(36,255,255,255)));
        LinearLayout.LayoutParams inputP = new LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, dp(54));
        inputP.topMargin = dp(22);
        root.addView(input, inputP);

        TextView hint = text("下滑呼出 · 上滑仍是 APPS", 10, Color.argb(105,255,255,255), false);
        hint.setLetterSpacing(0.04f);
        LinearLayout.LayoutParams hintP = new LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT);
        hintP.topMargin = dp(10);
        hintP.bottomMargin = dp(10);
        root.addView(hint, hintP);

        ScrollView scroll = new ScrollView(this);
        scroll.setFillViewport(true);
        scroll.setClipToPadding(false);

        results = new LinearLayout(this);
        results.setOrientation(LinearLayout.VERTICAL);
        results.setPadding(0, dp(3), 0, dp(40));
        scroll.addView(results, new ScrollView.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT));
        root.addView(scroll, new LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, 0, 1f));

        setContentView(root);
        loadApps();
        render("");

        input.addTextChangedListener(new TextWatcher() {
            @Override public void beforeTextChanged(CharSequence s, int start, int count, int after) {}
            @Override public void onTextChanged(CharSequence s, int start, int before, int count) {
                render(s == null ? "" : s.toString());
            }
            @Override public void afterTextChanged(Editable s) {}
        });

        input.setOnEditorActionListener((v, actionId, event) -> {
            if (actionId == EditorInfo.IME_ACTION_SEARCH
                    || (event != null && event.getKeyCode() == KeyEvent.KEYCODE_ENTER)) {
                executePrimary(input.getText().toString());
                return true;
            }
            return false;
        });

        input.postDelayed(() -> {
            input.requestFocus();
            InputMethodManager imm = (InputMethodManager) getSystemService(INPUT_METHOD_SERVICE);
            if (imm != null) imm.showSoftInput(input, InputMethodManager.SHOW_IMPLICIT);
        }, 180L);
    }

    @Override
    protected void onResume() {
        super.onResume();
        enterImmersive();
    }

    @Override
    public void onBackPressed() {
        finishSearch();
    }

    private void finishSearch() {
        finish();
        overridePendingTransition(android.R.anim.fade_in, android.R.anim.fade_out);
    }

    private void loadApps() {
        PackageManager pm = getPackageManager();
        Intent query = new Intent(Intent.ACTION_MAIN);
        query.addCategory(Intent.CATEGORY_LAUNCHER);
        List<ResolveInfo> infos = pm.queryIntentActivities(query, 0);
        Map<String, AppEntry> unique = new LinkedHashMap<>();

        for (ResolveInfo ri : infos) {
            if (ri.activityInfo == null) continue;
            String pkg = ri.activityInfo.packageName;
            String cls = ri.activityInfo.name;
            if (pkg.equals(getPackageName())) continue;
            String key = new ComponentName(pkg, cls).flattenToShortString();
            if (unique.containsKey(key)) continue;

            CharSequence l = ri.loadLabel(pm);
            String label = l == null ? pkg : l.toString();
            Drawable icon;
            try { icon = ri.loadIcon(pm); }
            catch (Exception e) { icon = getDrawable(android.R.drawable.sym_def_app_icon); }
            unique.put(key, new AppEntry(label, pkg, cls, icon));
        }

        allApps.clear();
        allApps.addAll(unique.values());
        Collator c = Collator.getInstance(Locale.CHINA);
        Collections.sort(allApps, (a, b) -> c.compare(a.label, b.label));
    }

    private void render(String raw) {
        String q = raw == null ? "" : raw.trim();
        results.removeAllViews();

        if (q.isEmpty()) {
            addSection("SAGI ACTIONS");
            addActionRow("相机", "立即拍摄", null, this::openCamera);
            addActionRow("PRE-MATCH", "打开赛前准备", null, () -> openUrl(PREMATCH_URL));
            addActionRow("n8n", "打开自动化", null, () -> openUrl(N8N_URL));
            addActionRow("设置", "系统设置", null, () -> startActivity(new Intent(Settings.ACTION_SETTINGS)));
            addSection("TIP");
            addInfo("输入应用名称、12×46、网址或任意关键词");
            return;
        }

        Double calc = tryCalculate(q);
        if (calc != null) {
            addSection("CALCULATOR");
            String value = formatNumber(calc);
            addActionRow(value, q + " = " + value, null, () -> copyResult(value));
        }

        List<AppEntry> matches = findApps(q, 6);
        if (!matches.isEmpty()) {
            addSection("APPS");
            for (AppEntry app : matches) {
                addActionRow(app.label, app.packageName, app.icon, () -> launch(app));
            }
        }

        addSagiMatches(q);

        if (looksLikeUrl(q)) {
            addSection("OPEN");
            addActionRow(q, "直接打开网址", null, () -> openUrl(normalizeUrl(q)));
        }

        addSection("WEB");
        addActionRow("搜索网页", q, null, () -> webSearch(q));
    }

    private void addSagiMatches(String q) {
        String n = q.toLowerCase(Locale.ROOT);
        boolean any = false;
        if (containsAny(n, "相机", "camera", "拍照", "摄影")) {
            if (!any) { addSection("SAGI"); any = true; }
            addActionRow("相机", "立即拍摄", null, this::openCamera);
        }
        if (containsAny(n, "prematch", "pre-match", "赛前", "比赛准备")) {
            if (!any) { addSection("SAGI"); any = true; }
            addActionRow("PRE-MATCH", "打开赛前准备", null, () -> openUrl(PREMATCH_URL));
        }
        if (containsAny(n, "n8n", "自动化", "workflow")) {
            if (!any) { addSection("SAGI"); any = true; }
            addActionRow("n8n", "打开自动化", null, () -> openUrl(N8N_URL));
        }
        if (containsAny(n, "设置", "setting", "settings")) {
            if (!any) addSection("SAGI");
            addActionRow("设置", "系统设置", null, () -> startActivity(new Intent(Settings.ACTION_SETTINGS)));
        }
    }

    private boolean containsAny(String haystack, String... needles) {
        for (String n : needles) if (haystack.contains(n)) return true;
        return false;
    }

    private List<AppEntry> findApps(String q, int limit) {
        String needle = q.toLowerCase(Locale.ROOT);
        List<AppEntry> starts = new ArrayList<>();
        List<AppEntry> contains = new ArrayList<>();

        for (AppEntry app : allApps) {
            String label = app.label.toLowerCase(Locale.ROOT);
            String pkg = app.packageName.toLowerCase(Locale.ROOT);
            if (label.startsWith(needle)) starts.add(app);
            else if (label.contains(needle) || pkg.contains(needle)) contains.add(app);
        }

        List<AppEntry> out = new ArrayList<>();
        for (AppEntry a : starts) {
            if (out.size() >= limit) break;
            out.add(a);
        }
        for (AppEntry a : contains) {
            if (out.size() >= limit) break;
            out.add(a);
        }
        return out;
    }

    private void executePrimary(String raw) {
        String q = raw == null ? "" : raw.trim();
        if (q.isEmpty()) return;
        Double calc = tryCalculate(q);
        if (calc != null) {
            render(q);
            return;
        }
        List<AppEntry> apps = findApps(q, 1);
        if (!apps.isEmpty()) {
            launch(apps.get(0));
            return;
        }
        if (looksLikeUrl(q)) {
            openUrl(normalizeUrl(q));
            return;
        }
        webSearch(q);
    }

    private void addSection(String name) {
        TextView t = text(name, 9, Color.argb(115,255,255,255), true);
        t.setLetterSpacing(0.13f);
        LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT);
        p.topMargin = dp(14);
        p.bottomMargin = dp(7);
        p.leftMargin = dp(6);
        results.addView(t, p);
    }

    private void addInfo(String value) {
        TextView t = text(value, 12, muted, false);
        t.setPadding(dp(16), dp(15), dp(16), dp(15));
        t.setBackground(roundBg(Color.argb(20,255,255,255), 22, Color.argb(20,255,255,255)));
        results.addView(t, new LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT));
    }

    private void addActionRow(String primary, String secondary, Drawable iconDrawable, Runnable action) {
        LinearLayout row = new LinearLayout(this);
        row.setOrientation(LinearLayout.HORIZONTAL);
        row.setGravity(Gravity.CENTER_VERTICAL);
        row.setPadding(dp(13), dp(8), dp(13), dp(8));
        row.setBackground(roundBg(Color.argb(25,255,255,255), 23, Color.argb(22,255,255,255)));
        row.setClickable(true);
        row.setFocusable(true);
        row.setOnClickListener(v -> action.run());

        if (iconDrawable != null) {
            ImageView icon = new ImageView(this);
            icon.setImageDrawable(iconDrawable);
            row.addView(icon, new LinearLayout.LayoutParams(dp(42), dp(42)));
        } else {
            TextView dot = text("A·", 12, Color.rgb(255,75,58), true);
            dot.setGravity(Gravity.CENTER);
            dot.setBackground(roundBg(Color.argb(28,255,255,255), 20, Color.argb(24,255,255,255)));
            row.addView(dot, new LinearLayout.LayoutParams(dp(42), dp(42)));
        }

        LinearLayout copy = new LinearLayout(this);
        copy.setOrientation(LinearLayout.VERTICAL);
        copy.setGravity(Gravity.CENTER_VERTICAL);
        LinearLayout.LayoutParams cp = new LinearLayout.LayoutParams(0, dp(50), 1f);
        cp.leftMargin = dp(13);

        TextView p1 = text(primary, 14, white, true);
        p1.setMaxLines(1);
        copy.addView(p1);

        TextView p2 = text(secondary, 10, Color.argb(125,255,255,255), false);
        p2.setMaxLines(1);
        LinearLayout.LayoutParams p2p = new LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT);
        p2p.topMargin = dp(2);
        copy.addView(p2, p2p);
        row.addView(copy, cp);

        TextView arrow = text("›", 23, Color.argb(120,255,255,255), false);
        arrow.setGravity(Gravity.CENTER);
        row.addView(arrow, new LinearLayout.LayoutParams(dp(28), dp(42)));

        LinearLayout.LayoutParams rp = new LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, dp(66));
        rp.bottomMargin = dp(7);
        results.addView(row, rp);
    }

    private TextView text(String value, float size, int color, boolean bold) {
        TextView t = new TextView(this);
        t.setText(value);
        t.setTextSize(size);
        t.setTextColor(color);
        t.setTypeface(Typeface.create("sans-serif-rounded", bold ? Typeface.BOLD : Typeface.NORMAL));
        return t;
    }

    private GradientDrawable roundBg(int fill, int radiusDp, int stroke) {
        GradientDrawable bg = new GradientDrawable();
        bg.setColor(fill);
        bg.setCornerRadius(dp(radiusDp));
        bg.setStroke(dp(1), stroke);
        return bg;
    }

    private void launch(AppEntry app) {
        try {
            Intent i = new Intent(Intent.ACTION_MAIN);
            i.addCategory(Intent.CATEGORY_LAUNCHER);
            i.setComponent(new ComponentName(app.packageName, app.className));
            i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
            startActivity(i);
            finishSearch();
        } catch (Exception ignored) {}
    }

    private void openCamera() {
        try {
            startActivity(new Intent(MediaStore.INTENT_ACTION_STILL_IMAGE_CAMERA));
            finishSearch();
        } catch (Exception e) {
            try {
                startActivity(new Intent(MediaStore.ACTION_IMAGE_CAPTURE));
                finishSearch();
            } catch (Exception ignored) {}
        }
    }

    private void openUrl(String url) {
        try {
            startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse(url)));
            finishSearch();
        } catch (Exception ignored) {}
    }

    private void webSearch(String q) {
        try {
            Intent i = new Intent(Intent.ACTION_WEB_SEARCH);
            i.putExtra(SearchManager.QUERY, q);
            startActivity(i);
            finishSearch();
            return;
        } catch (Exception ignored) {}
        openUrl("https://www.baidu.com/s?wd=" + Uri.encode(q));
    }

    private boolean looksLikeUrl(String q) {
        String n = q.toLowerCase(Locale.ROOT);
        return n.startsWith("http://") || n.startsWith("https://")
                || (n.contains(".") && !n.contains(" ") && !n.matches(".*[+×*/÷()].*"));
    }

    private String normalizeUrl(String q) {
        String n = q.trim();
        if (n.startsWith("http://") || n.startsWith("https://")) return n;
        return "https://" + n;
    }

    private void copyResult(String value) {
        android.content.ClipboardManager cm =
                (android.content.ClipboardManager) getSystemService(CLIPBOARD_SERVICE);
        if (cm != null) {
            cm.setPrimaryClip(android.content.ClipData.newPlainText("SAGI SEARCH", value));
        }
    }

    private String formatNumber(double v) {
        if (Math.abs(v - Math.rint(v)) < 1e-10) return String.valueOf((long) Math.rint(v));
        String s = String.format(Locale.US, "%.8f", v);
        while (s.contains(".") && (s.endsWith("0") || s.endsWith("."))) {
            s = s.substring(0, s.length() - 1);
        }
        return s;
    }

    private Double tryCalculate(String raw) {
        String q = raw.replace('×', '*').replace('÷', '/').replace('−', '-').replace(" ", "");
        if (!q.matches("[0-9.+\\-*/()]+") || !q.matches(".*[+\\-*/()].*")) return null;
        try {
            Parser p = new Parser(q);
            double v = p.parseExpression();
            if (!p.atEnd() || Double.isNaN(v) || Double.isInfinite(v)) return null;
            return v;
        } catch (Exception e) {
            return null;
        }
    }

    private static class Parser {
        private final String s;
        private int pos = 0;
        Parser(String s) { this.s = s; }

        double parseExpression() {
            double v = parseTerm();
            while (true) {
                if (eat('+')) v += parseTerm();
                else if (eat('-')) v -= parseTerm();
                else return v;
            }
        }

        double parseTerm() {
            double v = parseFactor();
            while (true) {
                if (eat('*')) v *= parseFactor();
                else if (eat('/')) v /= parseFactor();
                else return v;
            }
        }

        double parseFactor() {
            if (eat('+')) return parseFactor();
            if (eat('-')) return -parseFactor();
            if (eat('(')) {
                double v = parseExpression();
                if (!eat(')')) throw new IllegalArgumentException("missing )");
                return v;
            }
            int start = pos;
            while (pos < s.length()
                    && (Character.isDigit(s.charAt(pos)) || s.charAt(pos) == '.')) pos++;
            if (start == pos) throw new IllegalArgumentException("number expected");
            return Double.parseDouble(s.substring(start, pos));
        }

        boolean eat(char c) {
            if (pos < s.length() && s.charAt(pos) == c) {
                pos++;
                return true;
            }
            return false;
        }

        boolean atEnd() { return pos == s.length(); }
    }

    @SuppressWarnings("deprecation")
    private void enterImmersive() {
        getWindow().setStatusBarColor(Color.TRANSPARENT);
        getWindow().setNavigationBarColor(Color.TRANSPARENT);
        getWindow().getDecorView().setSystemUiVisibility(
                View.SYSTEM_UI_FLAG_FULLSCREEN
                        | View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
                        | View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
                        | View.SYSTEM_UI_FLAG_LAYOUT_STABLE
        );
    }

    private int dp(int v) {
        return (int) (v * getResources().getDisplayMetrics().density + 0.5f);
    }

    private static class AppEntry {
        final String label;
        final String packageName;
        final String className;
        final Drawable icon;

        AppEntry(String label, String packageName, String className, Drawable icon) {
            this.label = label;
            this.packageName = packageName;
            this.className = className;
            this.icon = icon;
        }
    }
}
