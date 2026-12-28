package com.jbr.webviewtest;

import android.app.Activity;
import android.os.Bundle;
import android.os.SystemClock;
import android.util.Log;
import android.view.Menu;
import android.view.MenuItem;
import android.webkit.ConsoleMessage;
import android.webkit.WebChromeClient;
import android.webkit.WebView;
import android.webkit.WebViewClient;

/**
 * [AC252] "am start -S -n com.jbr.webviewtest/.Browse --es url URL": one WebView for tests by hand. Logs tag WVTEST:
 * onCreate, constructed, finished (milliseconds since onCreate), title and console messages. Back goes back in the
 * page history. Dialogs are the WebView's own. Rotation keeps the page (configChanges).
 */
public class Browse extends Activity {
    private WebView web;
    private long start;

    private void report(String what) {
        Log.i("WVTEST", what + " t=" + (SystemClock.uptimeMillis() - start));
    }

    @Override
    protected void onCreate(Bundle state) {
        super.onCreate(state);
        start = SystemClock.uptimeMillis();
        report("onCreate");
        web = new WebView(this);
        report("constructed");
        web.getSettings().setJavaScriptEnabled(true);
        web.getSettings().setDomStorageEnabled(true);
        web.setWebViewClient(new WebViewClient() {
            @Override
            public void onPageFinished(WebView view, String url) {
                report("finished " + url);
            }
        });
        web.setWebChromeClient(new WebChromeClient() {
            @Override
            public void onReceivedTitle(WebView view, String title) {
                report("title " + title);
            }

            @Override
            public boolean onConsoleMessage(ConsoleMessage message) {
                report("console " + message.message());
                return true;
            }
        });
        setContentView(web);
        String url = getIntent().getStringExtra("url");
        web.loadUrl(url != null ? url : "file:///android_asset/page.html");
    }

    @Override
    public void onBackPressed() {
        if (web.canGoBack()) web.goBack(); else super.onBackPressed();
    }

    @Override
    public boolean onCreateOptionsMenu(Menu menu) {
        menu.add("Forward");
        return true;
    }

    @Override
    public boolean onOptionsItemSelected(MenuItem item) {
        web.goForward();
        return true;
    }

    @Override
    protected void onPause() {
        report("pause");
        web.onPause();
        super.onPause();
    }

    @Override
    protected void onResume() {
        super.onResume();
        web.onResume();
        report("resume");
    }
}
