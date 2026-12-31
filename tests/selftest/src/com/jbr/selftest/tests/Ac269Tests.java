package com.jbr.selftest.tests;

import android.app.Activity;
import android.content.res.Configuration;
import android.os.Looper;
import android.view.View;

import static com.jbr.selftest.JbrCheck.assertEquals;

/** AC268: global drag has Android 7's value. AC269: the two-argument window callback reaches the old one. */
public class Ac269Tests {
    public void testGlobalDragValue() throws Exception {
        // by reflection: javac would inline the value of the jar the test was built against
        assertEquals(256, View.class.getField("DRAG_FLAG_GLOBAL").getInt(null));
    }

    public void testMultiWindowCallbackDelegates() {
        if (Looper.myLooper() == null) Looper.prepare();
        final boolean[] got = new boolean[1];
        Activity a = new Activity() {
            public void onMultiWindowModeChanged(boolean inWindow) { got[0] = inWindow; }
        };
        a.onMultiWindowModeChanged(true, new Configuration());
        assertEquals(true, got[0]);
    }
}
