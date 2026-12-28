package com.jbr.selftest.tests;

import android.content.ContentProvider;
import android.content.ContentResolver;
import android.content.ContentValues;
import android.content.Context;
import android.content.IContentProvider;
import android.content.SharedPreferences;
import android.content.res.AssetFileDescriptor;
import android.database.Cursor;
import android.media.AudioFormat;
import android.media.AudioRecord;
import android.media.MediaRecorder;
import android.net.Uri;
import android.os.Looper;
import android.provider.ContactsContract;
import android.text.method.TransformationMethod;
import android.view.ContextThemeWrapper;
import android.view.View;
import android.widget.RelativeLayout;
import android.widget.TableLayout;
import android.widget.TableRow;
import android.widget.TextView;

import java.io.File;
import java.lang.reflect.Constructor;
import java.lang.reflect.Field;
import java.text.DecimalFormatSymbols;
import java.util.Locale;

import static com.jbr.selftest.JbrCheck.*;

/** AC255: places where Android 10 returns and we threw, hung or gave another answer. */
public class Ac255BehaviourTests {
    private static Context context() throws Exception {
        if (Looper.myLooper() == null) Looper.prepareMainLooper();
        Class<?> at = Class.forName("android.app.ActivityThread");
        Context c = (Context) at.getMethod("getSystemContext").invoke(at.getMethod("systemMain").invoke(null));
        return new ContextThemeWrapper(c, android.R.style.Theme_Holo);
    }

    private static int spec(int mode, int size) {
        return View.MeasureSpec.makeMeasureSpec(size, mode);
    }

    public void testPreferenceNullRemoves() throws Exception {
        context();
        Constructor<?> c = Class.forName("android.app.SharedPreferencesImpl").getDeclaredConstructor(File.class, int.class);
        c.setAccessible(true);
        File f = new File("/data/local/tmp/ac255-" + System.nanoTime() + ".xml");
        SharedPreferences p = (SharedPreferences) c.newInstance(f, 0);
        p.edit().putString("k", "v").commit();
        p.edit().putString("k", null).putStringSet("never", null).commit();
        assertFalse("removed", p.contains("k"));
        assertFalse("never added", p.contains("never"));
        assertEquals("entries", 0, p.getAll().size());
        f.delete();
    }

    /** column 0 of the second row is empty: a virtual child that is null */
    public void testTableRowWithGapAndMatchParentCell() throws Exception {
        Context c = context();
        TableLayout table = new TableLayout(c);
        TableRow full = new TableRow(c);
        for (int column = 0; column < 3; column++) full.addView(new View(c), new TableRow.LayoutParams(10, 20));
        table.addView(full);
        TableRow gap = new TableRow(c);
        TableRow.LayoutParams tall = new TableRow.LayoutParams(1);
        tall.width = 10;
        tall.height = TableRow.LayoutParams.MATCH_PARENT;
        gap.addView(new View(c), tall);
        TableRow.LayoutParams low = new TableRow.LayoutParams(10, 20);
        low.column = 2;
        gap.addView(new View(c), low);
        table.addView(gap);
        table.measure(spec(View.MeasureSpec.AT_MOST, 100), spec(View.MeasureSpec.UNSPECIFIED, 0));
        assertEquals("cell height", 20, gap.getChildAt(0).getMeasuredHeight());
    }

    public void testGoneViewBelowItself() throws Exception {
        final Context c = context();
        final RelativeLayout r = new RelativeLayout(c);
        View a = new View(c);
        a.setId(1);
        a.setVisibility(View.GONE);
        RelativeLayout.LayoutParams lp = new RelativeLayout.LayoutParams(10, 10);
        lp.addRule(RelativeLayout.BELOW, 1);
        r.addView(a, lp);
        lp = new RelativeLayout.LayoutParams(10, 10);
        lp.addRule(RelativeLayout.BELOW, 1);
        r.addView(new View(c), lp);
        Thread t = new Thread() {
            public void run() {
                r.measure(spec(View.MeasureSpec.EXACTLY, 100), spec(View.MeasureSpec.EXACTLY, 100));
            }
        };
        t.setDaemon(true);
        t.start();
        t.join(5000);
        assertFalse("measure still runs", t.isAlive());
    }

    public void testTransformationThatReturnsNull() throws Exception {
        TextView t = new TextView(context());
        t.setTransformationMethod(new TransformationMethod() {
            public CharSequence getTransformation(CharSequence source, View view) { return null; }
            public void onFocusChanged(View v, CharSequence s, boolean f, int d, android.graphics.Rect r) { }
        });
        t.setText("abc");
        t.measure(spec(View.MeasureSpec.AT_MOST, 100), spec(View.MeasureSpec.AT_MOST, 100));
        assertEquals("abc", t.getText().toString());
    }

    public void testReleasedAudioRecordSetters() throws Exception {
        context();
        AudioRecord r = new AudioRecord(MediaRecorder.AudioSource.MIC, 8000, AudioFormat.CHANNEL_IN_MONO,
                AudioFormat.ENCODING_PCM_16BIT, 8192);
        r.release();
        assertEquals("marker", AudioRecord.ERROR_INVALID_OPERATION, r.setNotificationMarkerPosition(10));
        assertEquals("period", AudioRecord.ERROR_INVALID_OPERATION, r.setPositionNotificationPeriod(10));
    }

    /** a provider that has no photo file answers null */
    public void testContactPhotoWithoutFile() throws Exception {
        final Context c = context();
        final ContentProvider provider = new ContentProvider() {
            public boolean onCreate() { return true; }
            public Cursor query(Uri u, String[] p, String s, String[] a, String o) { return null; }
            public String getType(Uri u) { return null; }
            public Uri insert(Uri u, ContentValues v) { return null; }
            public int delete(Uri u, String s, String[] a) { return 0; }
            public int update(Uri u, ContentValues v, String s, String[] a) { return 0; }
            public AssetFileDescriptor openAssetFile(Uri u, String m) { return null; }
            public AssetFileDescriptor openTypedAssetFile(Uri u, String t, android.os.Bundle o) { return null; }
        };
        provider.attachInfo(c, null);
        final IContentProvider binder = (IContentProvider) ContentProvider.class.getMethod("getIContentProvider").invoke(provider);
        ContentResolver cr = new ContentResolver(c) {
            protected IContentProvider acquireProvider(Context x, String name) { return binder; }
            public boolean releaseProvider(IContentProvider p) { return true; }
            protected IContentProvider acquireUnstableProvider(Context x, String name) { return binder; }
            public boolean releaseUnstableProvider(IContentProvider p) { return true; }
            public void unstableProviderDied(IContentProvider p) { }
        };
        assertNull("stream", ContactsContract.Contacts.openContactPhotoInputStream(cr,
                Uri.parse("content://com.android.contacts/contacts/1"), true));
    }

    public void testSignsWithDirectionMarks() throws Exception {
        DecimalFormatSymbols s = new DecimalFormatSymbols(Locale.US);
        set(s, "minusSign", "\u200f-");
        set(s, "percent", "\u200e%\u200e");
        assertEquals("minus", '-', s.getMinusSign());
        assertEquals("percent", '%', s.getPercent());
        for (String tag : new String[] { "fa", "ar", "ar_EG", "iw", "ur" }) {
            DecimalFormatSymbols l = new DecimalFormatSymbols(new Locale(tag.substring(0, 2), tag.length() > 2 ? tag.substring(3) : ""));
            l.getMinusSign();
            l.getPercent();
        }
    }

    private static void set(Object o, String field, Object value) throws Exception {
        Field f = o.getClass().getDeclaredField(field);
        f.setAccessible(true);
        f.set(o, value);
    }
}
