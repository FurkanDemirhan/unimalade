package com.jbr.selftest.tests;

import android.animation.ObjectAnimator;

import static com.jbr.selftest.JbrCheck.*;

/** AC244: an ObjectAnimator without a target does nothing (LibreTube's player controls, media3). */
public class NullTargetAnimatorTests {
    public static class Box { public float v; public void setV(float x) { v = x; } public float getV() { return v; } }

    public void testNoTarget() {
        ObjectAnimator a = ObjectAnimator.ofFloat(null, "alpha", 0f, 1f);
        a.setDuration(100);
        a.setCurrentPlayTime(50);
        a.setupStartValues();
        a.setupEndValues();
        assertEquals(null, a.getTarget());
    }

    public void testTargetSetLater() {
        ObjectAnimator a = ObjectAnimator.ofFloat(null, "v", 2f, 2f);
        a.setDuration(100);
        a.setCurrentPlayTime(50);
        Box b = new Box();
        a.setTarget(b);
        a.setCurrentPlayTime(50);
        assertEquals(2f, b.v);
    }
}
