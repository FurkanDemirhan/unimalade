package com.jbr.selftest.tests;

import android.animation.ObjectAnimator;
import android.content.Context;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Matrix;
import android.graphics.Rect;
import android.graphics.drawable.ColorDrawable;
import android.graphics.drawable.Drawable;
import android.graphics.drawable.LayerDrawable;
import android.graphics.drawable.NinePatchDrawable;
import android.os.Looper;
import android.view.ContextThemeWrapper;
import android.view.View;
import android.widget.RelativeLayout;
import android.widget.Switch;
import android.widget.TabWidget;
import android.widget.TextView;
import android.widget.VideoView;

import java.lang.reflect.Field;

import static com.jbr.selftest.JbrCheck.*;

/** AC248: nulls that Android 10 accepts in views and drawables. */
public class Ac248ViewTests {
    private static Context context() throws Exception {
        if (Looper.myLooper() == null) Looper.prepareMainLooper();
        Class<?> at = Class.forName("android.app.ActivityThread");
        Context c = (Context) at.getMethod("getSystemContext").invoke(at.getMethod("systemMain").invoke(null));
        return new ContextThemeWrapper(c, android.R.style.Theme_Holo);
    }

    private static Canvas canvas() {
        return new Canvas(Bitmap.createBitmap(200, 100, Bitmap.Config.ARGB_8888));
    }

    private static void show(View v) {
        v.measure(View.MeasureSpec.makeMeasureSpec(200, View.MeasureSpec.AT_MOST),
                View.MeasureSpec.makeMeasureSpec(100, View.MeasureSpec.AT_MOST));
        v.layout(0, 0, 200, 100);
        v.draw(canvas());
    }

    public void testSwitchWithoutTrack() throws Exception {
        Switch s = new Switch(context());
        s.setTrackDrawable(null);
        show(s);
        s.jumpDrawablesToCurrentState();
    }

    public void testSwitchWithoutThumb() throws Exception {
        Switch s = new Switch(context());
        s.setThumbDrawable(null);
        show(s);
        s.jumpDrawablesToCurrentState();
    }

    public void testRelativeLayoutWithoutParams() throws Exception {
        Context c = context();
        RelativeLayout r = new RelativeLayout(c);
        r.addView(new View(c), 10, 10);
        r.measure(View.MeasureSpec.UNSPECIFIED, View.MeasureSpec.UNSPECIFIED);
        assertTrue("measured", r.getMeasuredWidth() >= 10);
    }

    public void testTabWidgetWithoutStrips() throws Exception {
        Context c = context();
        TabWidget t = new TabWidget(c);
        t.setStripEnabled(true);   // off in Holo
        t.addView(new TextView(c));
        t.setCurrentTab(0);
        t.setLeftStripDrawable((Drawable) null);
        t.setRightStripDrawable((Drawable) null);
        show(t);
    }

    public void testConcatNullMatrix() {
        canvas().concat((Matrix) null);
    }

    public void testEmptyLayer() {
        LayerDrawable d = new LayerDrawable(new Drawable[] { new ColorDrawable(Color.RED), null });
        d.setBounds(0, 0, 20, 20);
        d.setState(new int[] { android.R.attr.state_pressed });
        d.setLevel(5);
        d.setAlpha(100);
        d.setVisible(false, false);
        d.getPadding(new Rect());
        d.getIntrinsicWidth();
        d.getIntrinsicHeight();
        d.getOpacity();
        d.isStateful();
        assertNotNull("state", d.getConstantState());
        d.mutate();
        d.draw(canvas());
    }

    public void testNinePatchNullPadding() throws Exception {
        Context c = context();
        Bitmap b = BitmapFactory.decodeResource(c.getResources(), android.R.drawable.toast_frame);
        NinePatchDrawable n = new NinePatchDrawable(c.getResources(), b, b.getNinePatchChunk(), null, "t");
        assertFalse("no padding", n.getPadding(new Rect()));
    }

    public void testPropertyName() throws Exception {
        assertEquals("alpha", ObjectAnimator.ofFloat(new View(context()), View.ALPHA, 0f, 1f).getPropertyName());
    }

    public void testVideoWrapContent() throws Exception {
        VideoView v = new VideoView(context());
        for (String[] f : new String[][] { { "mVideoWidth", "100" }, { "mVideoHeight", "50" } }) {
            Field field = VideoView.class.getDeclaredField(f[0]);
            field.setAccessible(true);
            field.setInt(v, Integer.parseInt(f[1]));
        }
        int most = View.MeasureSpec.makeMeasureSpec(1000, View.MeasureSpec.AT_MOST);
        v.measure(most, most);
        assertEquals("width", 100, v.getMeasuredWidth());
        assertEquals("height", 50, v.getMeasuredHeight());
    }
}
