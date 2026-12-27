package com.jbr.webviewtest;

import android.app.Activity;
import android.os.Bundle;
import android.os.Handler;
import android.util.Log;
import android.view.View;
import android.webkit.JavascriptInterface;
import android.webkit.WebBackForwardList;
import android.webkit.WebChromeClient;
import android.webkit.WebView;
import android.webkit.WebViewClient;

/**
 * jbr [AC239]: loads assets/page.html, then scrolls, saves the state, loads a data: URL and returns.
 * Every result is one "WVTEST name=value" line; "WVTEST done" ends the run.
 */
public class Main extends Activity {
    private static final String PAGE = "file:///android_asset/page.html";
    private static final String DATA = "data:text/html,<title>data page</title><body>data: URL</body>";

    private final Handler handler = new Handler();
    private WebView web;
    private int step;

    private static void report(String name, String value) {
        Log.i("WVTEST", name + "=" + value);
    }

    public class Bridge {
        @JavascriptInterface
        public void report(String name, String value) {
            Main.report(name, value);
        }

        @JavascriptInterface
        public int add(int a, int b) {
            return a + b;
        }
    }

    @Override
    protected void onCreate(Bundle state) {
        super.onCreate(state);
        web = new WebView(this);
        // "am start ... --ez software true" tests the software draw path
        if (getIntent().getBooleanExtra("software", false)) {
            web.setLayerType(View.LAYER_TYPE_SOFTWARE, null);
        }
        web.getSettings().setJavaScriptEnabled(true);
        web.addJavascriptInterface(new Bridge(), "Android");
        web.setWebChromeClient(new WebChromeClient());
        web.setWebViewClient(new WebViewClient() {
            @Override
            public void onPageFinished(WebView view, String url) {
                report("finished", url.length() > 40 ? url.substring(0, 40) : url);
                // one step per load; a page may report "finished" twice
                if (url.startsWith("data:") && step == 1) {
                    step = 2;
                    handler.postDelayed(afterData, 2000);
                } else if (url.startsWith(PAGE) && step == 0) {
                    step = 1;
                    handler.postDelayed(afterPage, 3000);
                }
            }
        });
        setContentView(web);
        report("useragent", web.getSettings().getUserAgentString());
        web.loadUrl(PAGE);
    }

    private final Runnable afterPage = new Runnable() {
        @Override
        public void run() {
            report("title", web.getTitle());
            report("hardwareCanvas", Boolean.toString(web.isHardwareAccelerated()
                    && web.getLayerType() != View.LAYER_TYPE_SOFTWARE));
            web.scrollTo(0, 400);
            handler.postDelayed(new Runnable() {
                @Override
                public void run() {
                    report("scrollY", Integer.toString(web.getScrollY()));
                    web.loadUrl("javascript:Android.report('jsScrollY', Math.round(window.scrollY) + '')");
                    web.scrollTo(0, 0);
                    Bundle state = new Bundle();
                    WebBackForwardList list = web.saveState(state);
                    report("saveState", list == null ? "null" : list.getSize() + " entries, "
                            + state.size() + " keys");
                    web.loadUrl(DATA);
                }
            }, 2000);
        }
    };

    private final Runnable afterData = new Runnable() {
        @Override
        public void run() {
            report("dataTitle", web.getTitle());
            report("canGoBack", Boolean.toString(web.canGoBack()));
            web.goBack();   // the local page stays on screen for the screenshot
            handler.postDelayed(new Runnable() {
                @Override
                public void run() {
                    report("backTitle", web.getTitle());
                    report("done", "ok");
                }
            }, 3000);
        }
    };

    @Override
    protected void onPause() {
        report("pause", "ok");
        web.onPause();
        super.onPause();
    }

    @Override
    protected void onResume() {
        super.onResume();
        web.onResume();
        report("resume", "ok");
    }
}
