package com.jbr.selftest.tests;

import android.app.Fragment;
import android.content.Context;
import android.os.Looper;
import android.view.View;
import android.widget.ArrayAdapter;
import android.widget.HeaderViewListAdapter;
import android.widget.ListView;

import java.lang.reflect.Field;

import static com.jbr.selftest.JbrCheck.*;

/** AC245: header and footer after setAdapter (Android 4.4), setRetainInstance in a nested fragment (Android 7). */
public class LateHeaderTests {
    private static Context context() throws Exception {
        if (Looper.myLooper() == null) Looper.prepareMainLooper();
        Class<?> at = Class.forName("android.app.ActivityThread");
        return (Context) at.getMethod("getSystemContext").invoke(at.getMethod("systemMain").invoke(null));
    }

    private static ListView list(Context c) {
        ListView l = new ListView(c);
        l.setAdapter(new ArrayAdapter<String>(c, android.R.layout.simple_list_item_1, new String[] { "a", "b" }));
        return l;
    }

    public void testHeaderAfterAdapter() throws Exception {
        Context c = context();
        ListView l = list(c);
        View h = new View(c);
        l.addHeaderView(h);
        assertEquals(1, l.getHeaderViewsCount());
        assertEquals(3, l.getAdapter().getCount());
        assertTrue("wrapped", l.getAdapter() instanceof HeaderViewListAdapter);
        assertTrue("removed", l.removeHeaderView(h));
        assertEquals(2, l.getAdapter().getCount());
    }

    public void testFooterAfterAdapter() throws Exception {
        Context c = context();
        ListView l = list(c);
        View f = new View(c);
        l.addFooterView(f, null, false);
        assertEquals(3, l.getAdapter().getCount());
        assertFalse("not selectable", l.getAdapter().isEnabled(2));
        assertTrue("removed", l.removeFooterView(f));
    }

    public void testRetainNested() throws Exception {
        Fragment child = new Fragment();
        Field parent = Fragment.class.getDeclaredField("mParentFragment");
        parent.setAccessible(true);
        parent.set(child, new Fragment());
        child.setRetainInstance(true);
        assertEquals(true, child.getRetainInstance());
    }
}
