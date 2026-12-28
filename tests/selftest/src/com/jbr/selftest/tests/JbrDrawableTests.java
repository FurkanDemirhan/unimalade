package com.jbr.selftest.tests;

import android.content.res.AssetManager;
import android.content.res.Resources;
import android.content.res.TypedArray;
import android.util.TypedValue;

import dalvik.system.PathClassLoader;

import java.io.File;
import java.lang.reflect.Field;
import java.util.ArrayList;
import java.util.List;

import static com.jbr.selftest.JbrCheck.assertEquals;
import static com.jbr.selftest.JbrCheck.assertTrue;

/**
 * jbr [AC251]: every drawable of ours (jbr_*) can be loaded at this device's density. aapt drops bitmaps that exist
 * only in a density a product does not ask for and leaves the name behind: the Ten look then crashed every app.
 */
public class JbrDrawableTests {
    /** The framework's list of the look's drawables: they are not exported, so no R class names them. */
    public void testFramework() throws Exception {
        Resources res = Resources.getSystem();
        TypedArray all = res.obtainTypedArray(res.getIdentifier("jbr_ten_preload", "array", "android"));
        List<String> broken = new ArrayList<String>();
        for (int i = 0; i < all.length(); i++) {
            TypedValue v = all.peekValue(i);
            int id = v.resourceId != 0 ? v.resourceId : v.data;
            try {
                if (res.getDrawable(id) == null) broken.add(Integer.toHexString(id));
            } catch (RuntimeException e) {
                broken.add(Integer.toHexString(id));
            }
        }
        report("framework", broken, all.length(), 100);
    }

    public void testSystemApps() throws Exception {
        String[][] apps = { { "SystemUI", "com.android.systemui" }, { "Settings", "com.android.settings" },
                { "Launcher2", "com.android.launcher" } };
        for (String[] app : apps) {
            String apk = "/system/app/" + app[0] + ".apk";
            if (!new File(apk).exists()) continue;
            AssetManager assets = AssetManager.class.newInstance();
            AssetManager.class.getMethod("addAssetPath", String.class).invoke(assets, apk);
            Resources res = new Resources(assets, Resources.getSystem().getDisplayMetrics(),
                    Resources.getSystem().getConfiguration());
            check(res, new PathClassLoader(apk, ClassLoader.getSystemClassLoader()).loadClass(app[1] + ".R$drawable"), 1);
        }
    }

    private static void check(Resources res, Class<?> names, int atLeast) throws Exception {
        List<String> broken = new ArrayList<String>();
        int count = 0;
        for (Field f : names.getFields()) {
            if (!f.getName().startsWith("jbr_")) continue;
            count++;
            try {
                if (res.getDrawable(f.getInt(null)) == null) broken.add(f.getName());
            } catch (RuntimeException e) {
                broken.add(f.getName());
            }
        }
        report(names.getName(), broken, count, atLeast);
    }

    private static void report(String where, List<String> broken, int count, int atLeast) {
        assertTrue(where + ": only " + count + " jbr drawables found", count >= atLeast);
        assertEquals(where + ": " + broken.size() + " of " + count + " cannot be loaded, first "
                + (broken.isEmpty() ? "" : broken.get(0)), 0, broken.size());
    }
}
