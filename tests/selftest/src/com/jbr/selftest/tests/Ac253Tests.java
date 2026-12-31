package com.jbr.selftest.tests;

import android.content.Context;

import java.lang.reflect.Method;
import java.util.List;

import static com.jbr.selftest.JbrCheck.assertEquals;
import static com.jbr.selftest.JbrCheck.assertTrue;
import static com.jbr.selftest.tests.RoundSDevice.ctx;

/** jbr [AC253]: which apps get the modern web view, and the Settings page that says so. */
public class Ac253Tests {
    private static boolean modern(String mode, String apps, String pkg) throws Exception {
        Method m = Class.forName("android.webkit.WebViewFactory")
                .getMethod("jbrUsesModern", String.class, String.class, String.class);
        return (Boolean) m.invoke(null, mode, apps, pkg);
    }

    public void testRule() throws Exception {
        for (String on : new String[] { "", "apps", "true", "1", null }) {   // unset and r180's saved values
            assertEquals(on, true, modern(on, null, "a.b"));
        }
        assertEquals("global switch", false, modern("0", null, "a.b"));
        assertEquals("turned off for this app", false, modern("", "x.y,a.b", "a.b"));
        assertEquals("another one is off", true, modern("", "x.y", "a.b"));
        assertEquals("whole names only", true, modern("", "a.bc,xa.b", "a.b"));
        assertEquals("Browser needs the old one", false, modern("true", null, "com.android.browser"));
        assertEquals("no package", false, modern("true", null, null));
    }

    /** AC272: two starts that died, then the old engine; a new provider or ROM tries again. */
    public void testStartGuard() throws Exception {
        Method may = Class.forName("android.webkit.WebViewFactory")
                .getMethod("jbrMayStart", java.io.File.class, String.class);
        java.io.File guard = java.io.File.createTempFile("guard", null, new java.io.File("/data/local/tmp"));
        try {
            assertEquals("first", true, may.invoke(null, guard, "1 a"));
            assertEquals("second", true, may.invoke(null, guard, "1 a"));
            assertEquals("died twice", false, may.invoke(null, guard, "1 a"));
            assertEquals("updated", true, may.invoke(null, guard, "2 a"));
            assertEquals("once more", true, may.invoke(null, guard, "2 a"));
            guard.setLastModified(System.currentTimeMillis() - 8L * 24 * 60 * 60 * 1000);
            assertEquals("forgotten after a week", true, may.invoke(null, guard, "2 a"));
        } finally {
            guard.delete();
        }
    }

    public void testPage() throws Exception {
        Class<?> pages = ctx().createPackageContext("com.android.settings",
                Context.CONTEXT_INCLUDE_CODE | Context.CONTEXT_IGNORE_SECURITY)
                .getClassLoader().loadClass("com.android.settings.JbrPages");
        Method items = pages.getDeclaredMethod("items", String.class);
        items.setAccessible(true);
        assertTrue("sub-page has rows", ((List<?>) items.invoke(null, "webview")).size() >= 3);
    }
}
