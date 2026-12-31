package com.jbr.selftest.tests;

import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.graphics.BitmapRegionDecoder;
import android.graphics.Rect;

import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;

import static com.jbr.selftest.JbrCheck.assertEquals;
import static com.jbr.selftest.JbrCheck.assertTrue;

/** AC270: inBitmap as API 19 for apps of target 19 and up, the 4.2 rule below. */
public class Ac270Tests {
    private static final int RED = 0xffff0000;

    private static byte[] picture(int w, int h, Bitmap.CompressFormat format) {
        Bitmap b = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888);
        b.eraseColor(RED);
        ByteArrayOutputStream out = new ByteArrayOutputStream();
        b.compress(format, 100, out);
        return out.toByteArray();
    }

    /** Sets the process's target SDK, gives the old one back. */
    private static int target(int sdk) throws Exception {
        Class<?> c = Class.forName("dalvik.system.VMRuntime");
        Object vm = c.getMethod("getRuntime").invoke(null);
        int old = (Integer) c.getMethod("getTargetSdkVersion").invoke(vm);
        c.getMethod("setTargetSdkVersion", int.class).invoke(vm, sdk);
        return old;
    }

    private static BitmapFactory.Options into(Bitmap b) {
        BitmapFactory.Options o = new BitmapFactory.Options();
        o.inBitmap = b;
        o.inMutable = true;
        return o;
    }

    private static Bitmap big() {
        return Bitmap.createBitmap(64, 64, Bitmap.Config.ARGB_8888);   // 16384 bytes
    }

    private static void check(Bitmap reuse, Bitmap got, int w, int h) {
        assertTrue("same object", got == reuse);
        assertEquals(w, got.getWidth());
        assertEquals(h, got.getHeight());
        assertEquals(16384, got.getAllocationByteCount());
        assertEquals(got.getRowBytes() * h, got.getByteCount());
        assertEquals(RED, got.getPixel(w - 1, h - 1));
    }

    private static void refused(byte[] data, BitmapFactory.Options o) {
        try {
            BitmapFactory.decodeByteArray(data, 0, data.length, o);
        } catch (IllegalArgumentException e) {
            return;
        }
        assertTrue("IllegalArgumentException expected", false);
    }

    public void testSmallerOddSizesAndSampled() throws Exception {
        int old = target(29);
        try {
            for (Bitmap.CompressFormat f : new Bitmap.CompressFormat[] {
                    Bitmap.CompressFormat.PNG, Bitmap.CompressFormat.JPEG, Bitmap.CompressFormat.WEBP }) {
                byte[] data = picture(37, 21, f);
                Bitmap reuse = big();
                Bitmap got = BitmapFactory.decodeByteArray(data, 0, data.length, into(reuse));
                assertTrue("same object " + f, got == reuse && got.getWidth() == 37 && got.getHeight() == 21);
            }
            byte[] data = picture(37, 21, Bitmap.CompressFormat.PNG);
            Bitmap reuse = big();
            check(reuse, BitmapFactory.decodeByteArray(data, 0, data.length, into(reuse)), 37, 21);
            BitmapFactory.Options o = into(reuse);
            o.inSampleSize = 3;
            check(reuse, BitmapFactory.decodeStream(new ByteArrayInputStream(data), null, o), 12, 7);
            o = into(reuse);
            o.inPreferredConfig = Bitmap.Config.RGB_565;
            byte[] jpeg = picture(37, 21, Bitmap.CompressFormat.JPEG);
            Bitmap got = BitmapFactory.decodeByteArray(jpeg, 0, jpeg.length, o);
            assertTrue("565", got == reuse && got.getConfig() == Bitmap.Config.RGB_565 && got.getRowBytes() == 74);
        } finally {
            target(old);
        }
    }

    public void testScaled() throws Exception {
        int old = target(29);
        try {
            byte[] data = picture(20, 10, Bitmap.CompressFormat.PNG);
            Bitmap reuse = big();
            BitmapFactory.Options o = into(reuse);
            o.inDensity = 160;
            o.inTargetDensity = 320;
            check(reuse, BitmapFactory.decodeStream(new ByteArrayInputStream(data), null, o), 40, 20);
            assertEquals(320, reuse.getDensity());
            o.inTargetDensity = 1600;   // 200x100 does not fit
            try {
                BitmapFactory.decodeStream(new ByteArrayInputStream(data), null, o);
                assertTrue("IllegalArgumentException expected", false);
            } catch (IllegalArgumentException expected) {
                assertEquals(40, reuse.getWidth());
            }
        } finally {
            target(old);
        }
    }

    public void testTooSmallImmutableRecycled() throws Exception {
        int old = target(29);
        try {
            byte[] data = picture(65, 64, Bitmap.CompressFormat.PNG);   // one column too many
            Bitmap reuse = big();
            reuse.eraseColor(0xff00ff00);
            refused(data, into(reuse));
            assertEquals(64, reuse.getWidth());
            assertEquals(0xff00ff00, reuse.getPixel(63, 63));
            byte[] small = picture(5, 3, Bitmap.CompressFormat.PNG);
            Bitmap fixed = big().copy(Bitmap.Config.ARGB_8888, false);
            Bitmap got = BitmapFactory.decodeByteArray(small, 0, small.length, into(fixed));
            assertTrue("immutable one is left alone", got != fixed && got.getWidth() == 5 && fixed.getWidth() == 64);
            Bitmap gone = big();
            gone.recycle();
            refused(small, into(gone));
        } finally {
            target(old);
        }
    }

    public void testOldTargetKeepsExactSize() throws Exception {
        int old = target(18);
        try {
            byte[] data = picture(37, 21, Bitmap.CompressFormat.PNG);
            refused(data, into(big()));
            Bitmap exact = Bitmap.createBitmap(37, 21, Bitmap.Config.ARGB_8888);
            assertTrue("exact size", BitmapFactory.decodeByteArray(data, 0, data.length, into(exact)) == exact);
        } finally {
            target(old);
        }
    }

    public void testRegionDecoderKeepsSize() throws Exception {
        int old = target(29);
        try {
            byte[] data = picture(37, 21, Bitmap.CompressFormat.PNG);
            BitmapRegionDecoder d = BitmapRegionDecoder.newInstance(data, 0, data.length, false);
            Bitmap reuse = Bitmap.createBitmap(8, 8, Bitmap.Config.ARGB_8888);
            Bitmap got = d.decodeRegion(new Rect(0, 0, 30, 20), into(reuse));
            assertTrue("clipped into it", got == reuse && got.getWidth() == 8 && got.getPixel(7, 7) == RED);
            reuse.recycle();
            try {
                d.decodeRegion(new Rect(0, 0, 8, 8), into(reuse));
                assertTrue("IllegalArgumentException expected", false);
            } catch (IllegalArgumentException expected) {
            }
            d.recycle();
        } finally {
            target(old);
        }
    }
}
