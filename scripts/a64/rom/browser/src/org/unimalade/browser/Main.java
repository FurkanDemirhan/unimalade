package org.unimalade.browser;

import android.app.Activity;
import android.app.DownloadManager;
import android.content.Intent;
import android.net.Uri;
import android.os.Bundle;
import android.os.Environment;
import android.text.InputType;
import android.view.KeyEvent;
import android.view.inputmethod.EditorInfo;
import android.webkit.DownloadListener;
import android.webkit.URLUtil;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.EditText;
import android.widget.LinearLayout;
import android.widget.TextView;

/** An address bar over one web view; Back goes back, downloads go to the Download folder. */
public class Main extends Activity {
    private WebView web;
    private EditText bar;

    @Override protected void onCreate(Bundle state) {
        super.onCreate(state);
        LinearLayout all = new LinearLayout(this);
        all.setOrientation(LinearLayout.VERTICAL);
        bar = new EditText(this);
        bar.setSingleLine(true);
        bar.setHint("Search or type an address");
        bar.setInputType(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_URI);
        bar.setImeOptions(EditorInfo.IME_ACTION_GO);
        bar.setSelectAllOnFocus(true);
        bar.setOnEditorActionListener(new TextView.OnEditorActionListener() {
            @Override public boolean onEditorAction(TextView v, int action, KeyEvent e) {
                if (e != null && e.getAction() != KeyEvent.ACTION_DOWN) return true;
                load(bar.getText().toString().trim());
                web.requestFocus();
                return true;
            }
        });
        web = new WebView(this);
        web.getSettings().setJavaScriptEnabled(true);
        web.getSettings().setDomStorageEnabled(true);
        web.getSettings().setBuiltInZoomControls(true);
        web.getSettings().setDisplayZoomControls(false);
        web.setWebViewClient(new WebViewClient() {
            @Override public void onPageFinished(WebView v, String url) {
                if (!bar.hasFocus()) bar.setText(url);
            }
        });
        web.setDownloadListener(new DownloadListener() {
            @Override public void onDownloadStart(String url, String agent, String disposition, String type, long length) {
                if (!url.startsWith("http")) return;   // DownloadManager takes nothing else
                String name = URLUtil.guessFileName(url, disposition, type);
                DownloadManager.Request r = new DownloadManager.Request(Uri.parse(url));
                r.setDestinationInExternalPublicDir(Environment.DIRECTORY_DOWNLOADS, name);
                r.setNotificationVisibility(DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED);
                ((DownloadManager) getSystemService(DOWNLOAD_SERVICE)).enqueue(r);
            }
        });
        all.addView(bar, new LinearLayout.LayoutParams(-1, -2));
        all.addView(web, new LinearLayout.LayoutParams(-1, 0, 1));
        setContentView(all);
        if (state == null || web.restoreState(state) == null) open(getIntent());
    }

    private void open(Intent i) {
        if (i.getData() != null) load(i.getData().toString());
    }

    private void load(String s) {
        if (s.length() == 0) return;
        if (!s.matches("(?i)(https?|about):.*"))
            s = s.indexOf(' ') < 0 && s.indexOf('.') > 0 ? "https://" + s : "https://duckduckgo.com/?q=" + Uri.encode(s);
        web.loadUrl(s);
    }

    @Override protected void onNewIntent(Intent i) { open(i); }
    @Override protected void onSaveInstanceState(Bundle out) { super.onSaveInstanceState(out); web.saveState(out); }
    @Override public void onBackPressed() { if (web.canGoBack()) web.goBack(); else super.onBackPressed(); }
}
