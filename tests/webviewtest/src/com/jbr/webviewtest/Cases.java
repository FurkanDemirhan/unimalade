package com.jbr.webviewtest;

import android.app.Activity;
import android.app.AlertDialog;
import android.content.ComponentCallbacks2;
import android.graphics.Color;
import android.os.Bundle;
import android.os.Handler;
import android.util.Log;
import android.view.View;
import android.view.ViewGroup;
import android.webkit.ConsoleMessage;
import android.webkit.WebChromeClient;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.AbsListView;
import android.widget.BaseAdapter;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.ListView;
import android.widget.TextView;

/**
 * jbr [AC239]: "am start -S -n com.jbr.webviewtest/.Cases --es case NAME", NAME one of multi, transparent, dialog,
 * list, layer, lifecycle, background (press Home once it shows). Each ends with "WVTEST NAME=done".
 * [AC250] "--es case url [--es url X]": X (default: assets/modern.html) with JavaScript, console lines and titles logged.
 */
public class Cases extends Activity {
    private final Handler handler = new Handler();
    private String name;

    private WebView page(String color, String text) {
        WebView web = new WebView(this);
        String rows = "";
        for (int i = 1; i <= 20; i++) rows += "<p>" + text + " line " + i + "</p>";
        web.loadDataWithBaseURL(null, "<body style='margin:0;font:22px sans-serif;background:" + color + "'>"
                + "<h2 style='background:#00897b;color:#fff;margin:0;padding:8px'>" + text + "</h2>" + rows
                + "</body>", "text/html", "utf-8", null);
        return web;
    }

    private void done(int delay) {
        handler.postDelayed(new Runnable() {
            @Override
            public void run() {
                Log.i("WVTEST", name + "=done");
            }
        }, delay);
    }

    @Override
    protected void onCreate(Bundle state) {
        super.onCreate(state);
        name = getIntent().getStringExtra("case");
        FrameLayout root = new FrameLayout(this);
        root.setBackgroundColor(Color.RED);
        setContentView(root);
        if ("url".equals(name)) {
            url(root);
            return;
        } else if ("multi".equals(name)) {
            LinearLayout column = new LinearLayout(this);
            column.setOrientation(LinearLayout.VERTICAL);
            String[] colors = {"#fff3e0", "#e3f2fd", "#f1f8e9"};
            for (int i = 0; i < colors.length; i++) {
                column.addView(page(colors[i], "view " + i),
                        new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 0, 1));
            }
            root.addView(column);
        } else if ("transparent".equals(name)) {
            WebView web = page("transparent", "transparent over red");
            web.setBackgroundColor(Color.TRANSPARENT);
            root.addView(web);
        } else if ("dialog".equals(name)) {
            new AlertDialog.Builder(this).setTitle("dialog").setView(page("#fff", "in a dialog")).show();
        } else if ("layer".equals(name)) {
            WebView web = page("#fff", "hardware layer");
            web.setLayerType(View.LAYER_TYPE_HARDWARE, null);
            root.addView(web);
        } else if ("background".equals(name)) {
            background = page("#fff", "goes to the background");
            root.addView(background);
            return;
        } else if ("list".equals(name)) {
            list(root);
            return;
        } else {
            lifecycle(root, 0);
            return;
        }
        done(8000);
    }

    private void url(FrameLayout root) {
        final WebView web = new WebView(this);
        web.getSettings().setJavaScriptEnabled(true);
        web.getSettings().setDomStorageEnabled(true);
        web.setWebChromeClient(new WebChromeClient() {
            @Override
            public boolean onConsoleMessage(ConsoleMessage message) {
                Log.i("WVTEST", "console=" + message.message());
                return true;
            }
        });
        web.setWebViewClient(new WebViewClient() {
            @Override
            public void onPageFinished(WebView view, String url) {
                Log.i("WVTEST", "finished=" + url + " title=" + view.getTitle());
            }

            @Override
            public void onReceivedError(WebView view, int code, String description, String url) {
                Log.i("WVTEST", "error=" + code + " " + description + " " + url);
            }
        });
        root.addView(web);
        String url = getIntent().getStringExtra("url");
        if (url != null) {
            web.loadUrl(url);
        } else {   // an https base: a secure context, so that today's APIs are there
            web.loadDataWithBaseURL("https://test.invalid/", asset("modern.html"), "text/html", "utf-8", null);
        }
    }

    private String asset(String file) {
        try {
            java.io.InputStream in = getAssets().open(file);
            java.util.Scanner s = new java.util.Scanner(in, "utf-8").useDelimiter("\\A");
            String text = s.hasNext() ? s.next() : "";
            in.close();
            return text;
        } catch (java.io.IOException e) {
            throw new RuntimeException(e);
        }
    }

    private WebView background;

    /** Trim memory and destroy while the window has no surface any more. */
    @Override
    protected void onStop() {
        super.onStop();
        if (background == null) return;
        handler.postDelayed(new Runnable() {
            @Override
            public void run() {
                getApplication().onTrimMemory(ComponentCallbacks2.TRIM_MEMORY_COMPLETE);
                ((ViewGroup) background.getParent()).removeView(background);
                background.destroy();
                background = null;
                done(2000);
            }
        }, 3000);
    }

    private void list(FrameLayout root) {
        final ListView list = new ListView(this);
        list.setBackgroundColor(Color.WHITE);
        list.setAdapter(new BaseAdapter() {
            @Override public int getCount() { return 24; }
            @Override public Object getItem(int position) { return position; }
            @Override public long getItemId(int position) { return position; }
            @Override public int getViewTypeCount() { return 2; }
            @Override public int getItemViewType(int position) { return position % 6 == 1 ? 1 : 0; }

            @Override
            public View getView(int position, View old, ViewGroup parent) {
                if (old != null) return old;
                if (getItemViewType(position) == 1) {
                    WebView web = page("#fff3e0", "row " + position);
                    web.setLayoutParams(new AbsListView.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 220));
                    return web;
                }
                TextView text = new TextView(Cases.this);
                text.setTextSize(24);
                text.setTextColor(Color.BLACK);
                text.setPadding(16, 24, 16, 24);
                text.setText("list row " + position);
                return text;
            }
        });
        root.addView(list);
        for (int i = 1; i <= 8; i++) {
            final int to = i % 2 == 1 ? 18 : 0;
            handler.postDelayed(new Runnable() {
                @Override
                public void run() {
                    list.smoothScrollToPosition(to);
                }
            }, 3000 + i * 1500);
        }
        done(20000);
    }

    /** Trim memory, then destroy the view and make a new one: both free Chromium's GL resources. */
    private void lifecycle(final FrameLayout root, final int round) {
        final WebView web = page("#fff", "round " + round);
        root.addView(web);
        if (round == 3) {
            done(5000);
            return;
        }
        handler.postDelayed(new Runnable() {
            @Override
            public void run() {
                web.scrollTo(0, 200);
                getApplication().onTrimMemory(ComponentCallbacks2.TRIM_MEMORY_COMPLETE);
                Log.i("WVTEST", "trim=" + round);
            }
        }, 4000);
        handler.postDelayed(new Runnable() {
            @Override
            public void run() {
                web.invalidate();
            }
        }, 5000);
        handler.postDelayed(new Runnable() {
            @Override
            public void run() {
                if (round == 1) {   // destroy while attached
                    web.destroy();
                    root.removeView(web);
                } else {
                    root.removeView(web);
                    web.destroy();
                }
                Log.i("WVTEST", "destroyed=" + round);
                lifecycle(root, round + 1);
            }
        }, 7000);
    }
}
