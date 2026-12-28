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
        for (String off : new String[] { "", "0", "false", "junk" }) {
            assertEquals(off, false, modern(off, "a.b", "a.b"));
        }
        assertEquals("chosen", true, modern("apps", "x.y,a.b", "a.b"));
        assertEquals("not chosen", false, modern("apps", "x.y", "a.b"));
        assertEquals("whole names only", false, modern("apps", "a.bc,xa.b", "a.b"));
        assertEquals("nothing chosen", false, modern("apps", null, "a.b"));
        assertEquals("all", true, modern("true", null, "a.b"));
        assertEquals("all, as AC239 set it", true, modern("1", null, "a.b"));
        assertEquals("Browser needs the old one", false, modern("true", null, "com.android.browser"));
        assertEquals("no package", false, modern("true", null, null));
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
