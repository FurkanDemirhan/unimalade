package com.jbr.selftest.tests;

import android.app.Activity;
import android.content.ClipData;
import android.content.Context;
import android.content.Intent;
import android.graphics.Bitmap;
import android.media.ExifInterface;
import android.net.Uri;
import android.os.Looper;
import android.os.Parcel;
import android.os.Parcelable;
import android.util.AtomicFile;

import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileOutputStream;
import java.security.MessageDigest;
import java.util.zip.ZipOutputStream;

import static com.jbr.selftest.JbrCheck.*;

/** AC248: places where Android 10 returns and we threw (or gave another answer). */
public class Ac248AppTests {
    public static class Own implements Parcelable {
        public int describeContents() { return 0; }
        public void writeToParcel(Parcel p, int f) { p.writeInt(1); }
    }

    private static Context context() throws Exception {
        if (Looper.myLooper() == null) Looper.prepareMainLooper();
        Class<?> at = Class.forName("android.app.ActivityThread");
        return (Context) at.getMethod("getSystemContext").invoke(at.getMethod("systemMain").invoke(null));
    }

    private static File dir() {
        File d = new File("/data/local/tmp/ac248-" + System.nanoTime());
        assertTrue("mkdir", d.mkdirs());
        return d;
    }

    public void testClipUnreadableUri() throws Exception {
        ClipData.Item item = new ClipData.Item(Uri.parse("content://com.jbr.selftest.none/x"));
        assertEquals("", item.coerceToText(context()).toString());
        assertEquals("", item.coerceToStyledText(context()).toString());
    }

    public void testReferrerWithUnknownExtra() throws Exception {
        context();
        Intent in = new Intent("x");
        in.putExtra("own", new Own());
        Parcel p = Parcel.obtain();
        in.writeToParcel(p, 0);
        p.setDataPosition(0);
        Activity a = new Activity();
        a.setIntent(Intent.CREATOR.createFromParcel(p));
        assertNull("referrer", a.getReferrer());
    }

    public void testExifRemoveTag() throws Exception {
        File f = new File(dir(), "a.jpg");
        FileOutputStream out = new FileOutputStream(f);
        Bitmap.createBitmap(8, 8, Bitmap.Config.ARGB_8888).compress(Bitmap.CompressFormat.JPEG, 90, out);
        out.close();
        ExifInterface e = new ExifInterface(f.getPath());
        e.setAttribute(ExifInterface.TAG_MAKE, "maker");
        e.setAttribute(ExifInterface.TAG_MODEL, "model");
        e.saveAttributes();
        e = new ExifInterface(f.getPath());
        e.setAttribute(ExifInterface.TAG_MAKE, null);
        e.saveAttributes();
        e = new ExifInterface(f.getPath());
        assertNull("make", e.getAttribute(ExifInterface.TAG_MAKE));
        assertEquals("model", e.getAttribute(ExifInterface.TAG_MODEL));
    }

    public void testAtomicFileDeepPath() throws Exception {
        AtomicFile a = new AtomicFile(new File(dir(), "one/two/file"));
        FileOutputStream out = a.startWrite();
        out.write(1);
        a.finishWrite(out);
        assertEquals("length", 1, a.readFully().length);
    }

    public void testLongPropertyName() throws Exception {
        Class<?> sp = Class.forName("android.os.SystemProperties");
        String key = "ro.jbr.a.property.name.longer.than.thirty.one.characters";
        assertEquals("", sp.getMethod("get", String.class).invoke(null, key));
        assertEquals("d", sp.getMethod("get", String.class, String.class).invoke(null, key, "d"));
        assertEquals(7, sp.getMethod("getInt", String.class, int.class).invoke(null, key, 7));
    }

    public void testDigestIsEqualNull() {
        assertFalse("null", MessageDigest.isEqual(null, new byte[0]));
        assertTrue("both null", MessageDigest.isEqual(null, null));
    }

    public void testEmptyZip() throws Exception {
        ByteArrayOutputStream b = new ByteArrayOutputStream();
        new ZipOutputStream(b).close();
        assertEquals("end record", 22, b.size());
    }
}
