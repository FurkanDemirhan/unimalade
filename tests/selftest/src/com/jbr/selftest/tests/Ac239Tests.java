package com.jbr.selftest.tests;

import android.content.pm.ApplicationInfo;
import android.content.res.AssetManager;
import android.content.res.Configuration;
import android.content.res.Resources;
import android.content.res.TypedArray;
import android.content.res.XmlResourceParser;
import android.util.Base64;
import android.util.DisplayMetrics;

import java.io.File;
import java.io.FileOutputStream;
import java.lang.reflect.Method;
import java.util.zip.ZipEntry;
import java.util.zip.ZipOutputStream;

import static com.jbr.selftest.JbrCheck.assertEquals;
import static com.jbr.selftest.JbrCheck.assertTrue;

/**
 * jbr [AC239]: shared-library resources (package id 0x00, loaded as 0x02) and the rule for which
 * package may be the WebView provider. The library is tests/webviewtest/mk_testlib.py's output.
 */
public class Ac239Tests {
    private static final int ATTR_A = 0x02010000;
    private static final int ATTR_B = 0x02010001;
    private static final int HELLO = 0x02020000;
    private static final int ALIAS = 0x02020001;
    private static final int STYLE_LIB = 0x02030000;
    private static final int STYLE_CHILD = 0x02030001;
    private static final int XML = 0x02040000;

    private static final String ARSC =
            "AgAMAHQEAAABAAAAAQAcAFgAAAACAAAAAAAAAAAAAAAkAAAAAAAAAAAAAAAUAAAACABmAHIAbwBtACAAbABpAGIAAAANAHIA" +
            "ZQBzAC8AeABtAGwALwB0AC4AeABtAGwAAAAAAAACIAEQBAAAAAAAAGMAbwBtAC4AagBiAHIALgB0AGUAcwB0AGwAaQBiAAAA" +
            "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA" +
            "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA" +
            "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA" +
            "AAAAAAAAAAAgAQAABAAAAIABAAAHAAAAAAAAAAEAHABgAAAABAAAAAAAAAAAAAAALAAAAAAAAAAAAAAADAAAABwAAAAqAAAA" +
            "BABhAHQAdAByAAAABgBzAHQAcgBpAG4AZwAAAAUAcwB0AHkAbABlAAAAAwB4AG0AbAAAAAEAHACMAAAABwAAAAAAAAAAAAAA" +
            "OAAAAAAAAAAAAAAADAAAABgAAAAmAAAANAAAAD4AAABMAAAABABsAGkAYgBBAAAABABsAGkAYgBCAAAABQBoAGUAbABsAG8A" +
            "AAAFAGEAbABpAGEAcwAAAAMATABpAGIAAAAFAEMAaABpAGwAZAAAAAEAdAAAAAAAAgIQABgAAAABAAAAAgAAAAAAAAAAAAAA" +
            "AQI4AHgAAAABAAAAAgAAAEAAAAAkAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAHAAAABAAAQAAAAAA" +
            "AAAAAAEAAAAAAAABCAAAEP//AAAQAAEAAQAAAAAAAAABAAAAAAAAAQgAABD//wAAAgIQABgAAAACAAAAAgAAAAAAAAAAAAAA" +
            "AQI4AGAAAAACAAAAAgAAAEAAAAAkAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAEAAAAAgAAAACAAAA" +
            "CAAAAwAAAAAIAAAAAwAAAAgAAAcAAAIAAgIQABgAAAADAAAAAgAAAAAAAAAAAAAAAQI4AIQAAAADAAAAAgAAAEAAAAAkAAAA" +
            "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAKAAAABAAAQAEAAAAQgADAQIAAAAAAAEACAAABwAAAgCYAAEB" +
            "CAAAHDMiEf8QAAEABQAAAAAAAwABAAAAAQABAAgAABAHAAAAAgIQABQAAAAEAAAAAQAAAAAAAAABAjgATAAAAAQAAAABAAAA" +
            "PAAAACQAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAIAAAABgAAAAgAAAMBAAAA";
    private static final String TEST_XML =
            "AwAIANQAAAABABwAWAAAAAQAAAAAAAAAAAAAACwAAAAAAAAAAAAAAAwAAAAYAAAAHgAAAAQAbABpAGIAQQAAAAQAdABlAHgA" +
            "dAAAAAEAYQAAAAUAcABsAGEAaQBuAAAAgAEIABAAAAAAAAEATwEBAQIBEABMAAAAAQAAAP//////////AgAAABQAFAACAAAA" +
            "AAAAAP////8AAAAA/////wgAAAcAAAIA/////wEAAAADAAAACAAAAwMAAAADARAAGAAAAAEAAAD//////////wIAAAA=";

    private static File library() throws Exception {
        File f = File.createTempFile("jbrlib", ".apk", new File("/data/local/tmp"));
        f.deleteOnExit();
        ZipOutputStream zip = new ZipOutputStream(new FileOutputStream(f));
        zip.putNextEntry(new ZipEntry("resources.arsc"));
        zip.write(Base64.decode(ARSC, Base64.DEFAULT));
        zip.putNextEntry(new ZipEntry("res/xml/t.xml"));
        zip.write(Base64.decode(TEST_XML, Base64.DEFAULT));
        zip.close();
        return f;
    }

    /** Resources whose table is already built when the library arrives, as in a running app. */
    private static Resources resources() throws Exception {
        AssetManager am = AssetManager.class.newInstance();
        Resources res = new Resources(am, new DisplayMetrics(), new Configuration());
        res.getString(android.R.string.ok);   // framework strings read, string blocks made
        assertTrue("library added", am.addAssetPathAsSharedLibrary(library().getPath()) != 0);
        return res;
    }

    public void testValuesAndDynamicReference() throws Exception {
        Resources res = resources();
        assertEquals("from lib", res.getString(HELLO));
        assertEquals("from lib", res.getString(ALIAS));
        assertEquals("id by name", HELLO, res.getIdentifier("hello", "string", "com.jbr.testlib"));
        assertTrue("framework unchanged", res.getString(android.R.string.ok).length() > 0);
    }

    public void testStylesWithLibraryAndFrameworkAttributes() throws Exception {
        Resources res = resources();
        Resources.Theme theme = res.newTheme();
        theme.applyStyle(STYLE_CHILD, true);
        // library attributes first, as the arrays of the library's R class are after the rewrite
        int[] attrs = { ATTR_A, ATTR_B, android.R.attr.textSize, android.R.attr.textColor };
        for (TypedArray a : new TypedArray[] { theme.obtainStyledAttributes(attrs),
                res.newTheme().obtainStyledAttributes(STYLE_CHILD, attrs) }) {
            assertEquals("parent's dynamic reference", "from lib", a.getString(0));
            assertEquals("own item", 7, a.getInt(1, 0));
            assertTrue("from the framework parent", a.hasValue(2));
            assertEquals("framework attribute in library style", 0xff112233, a.getColor(3, 0));
            a.recycle();
        }
        TypedArray b = res.newTheme().obtainStyledAttributes(STYLE_LIB, attrs);
        assertEquals("from lib", b.getString(0));
        assertTrue("no item in parent", !b.hasValue(1));
        b.recycle();
    }

    public void testCompiledXml() throws Exception {
        Resources res = resources();
        XmlResourceParser p = res.getXml(XML);
        while (p.next() != XmlResourceParser.START_TAG) { }
        assertEquals("attribute name id", ATTR_A, p.getAttributeNameResource(0));
        assertEquals("dynamic reference", HELLO, p.getAttributeResourceValue(0, 0));
        TypedArray a = res.newTheme().obtainStyledAttributes(p,
                new int[] { ATTR_A, android.R.attr.text }, 0, 0);
        assertEquals("from lib", a.getString(0));
        assertEquals("plain", a.getString(1));
        a.recycle();
        // a framework-only request has to get past the library attribute in front
        TypedArray b = res.obtainAttributes(p, new int[] { android.R.attr.text });
        assertEquals("plain", b.getString(0));
        b.recycle();
        p.close();
    }

    /** [AC250] A WebView of today is built with the application id 0x7f and becomes 0x02 only as a library. */
    public void testApplicationPackageAsLibrary() throws Exception {
        byte[] arsc = Base64.decode(ARSC, Base64.DEFAULT);
        int id = -1;   // ResTable_package: type 0x0200, header size, chunk size, id
        for (int i = 0; id < 0 && i + 12 <= arsc.length; i += 4) {
            if (arsc[i] == 0 && arsc[i + 1] == 2 && arsc[i + 2] == 0x20 && arsc[i + 3] == 1) id = i + 8;
        }
        assertTrue("package chunk found", id > 0);
        arsc[id] = 0x7f;
        File f = File.createTempFile("jbrapp", ".apk", new File("/data/local/tmp"));
        f.deleteOnExit();
        ZipOutputStream zip = new ZipOutputStream(new FileOutputStream(f));
        zip.putNextEntry(new ZipEntry("resources.arsc"));
        zip.write(arsc);
        zip.close();
        AssetManager plain = AssetManager.class.newInstance();
        plain.addAssetPath(f.getPath());
        assertEquals("as an application", "from lib",
                new Resources(plain, new DisplayMetrics(), new Configuration()).getString(0x7f020000));
        AssetManager am = AssetManager.class.newInstance();
        Resources res = new Resources(am, new DisplayMetrics(), new Configuration());
        res.getString(android.R.string.ok);
        assertTrue("library added", am.addAssetPathAsSharedLibrary(f.getPath()) != 0);
        assertEquals("as a library", "from lib", res.getString(HELLO));
        // [AC252] loading it must not change how a 0x00 library's attribute lists are merged
        testStylesWithLibraryAndFrameworkAttributes();
        testCompiledXml();
    }

    public void testProviderMustComeWithTheSystem() throws Exception {
        Method allowed = Class.forName("android.webkit.WebViewFactory")
                .getDeclaredMethod("isAllowedProvider", ApplicationInfo.class);
        allowed.setAccessible(true);
        ApplicationInfo info = new ApplicationInfo();
        info.enabled = true;
        info.sourceDir = "/data/app/com.android.webview-1.apk";
        assertEquals("installed by the user", false, ((Boolean) allowed.invoke(null, info)).booleanValue());
        info.flags = ApplicationInfo.FLAG_SYSTEM;
        assertEquals("system package", true, ((Boolean) allowed.invoke(null, info)).booleanValue());
    }
}
