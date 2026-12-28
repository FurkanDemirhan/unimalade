package com.jbr.selftest.tests;

import java.lang.reflect.Modifier;

import static com.jbr.selftest.JbrCheck.*;

/** AC258: members that are public in Android 10 and were hidden here (an app that uses one got an IllegalAccessError). */
public class Ac258HiddenTests {
    private static void open(String cls, String name, Class<?>... p) throws Exception {
        assertTrue(cls + "." + name, Modifier.isPublic(Class.forName(cls).getDeclaredMethod(name, p).getModifiers()));
    }

    public void testPublicMethods() throws Exception {
        open("android.view.View", "isAccessibilityFocused");
        open("android.view.ViewGroup", "onViewAdded", android.view.View.class);
        open("android.view.ViewGroup", "onViewRemoved", android.view.View.class);
        open("android.widget.TextView", "isSingleLine");
        open("android.widget.TextView", "getTextDirectionHeuristic");
        open("android.widget.ProgressBar", "getCurrentDrawable");
        open("android.preference.Preference", "persistStringSet", java.util.Set.class);
        open("android.preference.Preference", "getPersistedStringSet", java.util.Set.class);
        open("android.preference.PreferenceManager", "getDefaultSharedPreferencesName", android.content.Context.class);
        open("android.inputmethodservice.InputMethodService", "requestShowSelf", int.class);
        open("android.net.RouteInfo", "matches", java.net.InetAddress.class);
    }

    public void testPublicFields() throws Exception {
        for (String f : new String[] {"FOCUSABLE", "NOT_FOCUSABLE"})
            assertTrue(f, Modifier.isPublic(android.view.View.class.getDeclaredField(f).getModifiers()));
        assertTrue("closed", Modifier.isProtected(
                java.util.zip.InflaterInputStream.class.getDeclaredField("closed").getModifiers()));
    }
}
