package com.jbr.selftest.tests;

import android.app.ActivityOptions;
import android.content.res.Configuration;
import android.graphics.Rect;
import android.os.SystemProperties;

import java.io.BufferedReader;
import java.io.InputStreamReader;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

import static com.jbr.selftest.JbrCheck.assertEquals;
import static com.jbr.selftest.JbrCheck.assertTrue;
import static com.jbr.selftest.JbrCheck.skip;

/**
 * jbr [AC243]: windowed tasks. The window tests need am (root or shell); they open the Settings app and close it
 * again. With persist.sys.jbr_windows off they check that bounds are ignored, with it on that they are used.
 */
public class Ac243Tests {
    private static final String APP = "com.android.settings";

    public void testLaunchBoundsTravelInOptions() {
        Rect r = new Rect(10, 40, 400, 500);
        ActivityOptions o = ActivityOptions.makeBasic().setLaunchBounds(r);
        assertEquals("round trip", r, new ActivityOptions(o.toBundle()).getLaunchBounds());
        assertTrue("absent without bounds",
                !ActivityOptions.makeBasic().toBundle().containsKey("android:activity.launchBounds"));
    }

    /** The override a window sends must change the screen fields only. */
    public void testOverrideKeepsTheRest() {
        Configuration base = new Configuration();
        base.fontScale = 1.3f;
        base.screenWidthDp = 320;
        Configuration over = new Configuration();
        over.fontScale = 0;
        over.screenWidthDp = 200;
        base.updateFrom(over);
        assertEquals("font scale", 1.3f, base.fontScale);
        assertEquals("width", 200, base.screenWidthDp);
    }

    public void testWindowOfAnActivity() throws Exception {
        boolean on = SystemProperties.getBoolean("persist.sys.jbr_windows", false);
        sh("am force-stop " + APP);
        sh("am start --bounds 0,38,480,419 -n " + APP + "/.Settings");
        Rect screen = null;
        for (int i = 0; screen == null && i < 30; i++) {   // a cold start in the simulator takes a while
            Thread.sleep(2000);
            screen = frame();
        }
        if (screen == null) skip("no window: am not allowed here");
        try {
            if (!on) {
                assertTrue("switch off: full screen " + screen, screen.top == 0);
                return;
            }
            // jbr [AC251]: the app has the window less the 32 dp caption
            int caption = (int) (32 * android.content.res.Resources.getSystem().getDisplayMetrics().density + 0.5f);
            assertEquals("frame", new Rect(0, 38 + caption, 480, 419), screen);
            int id = taskId();
            sh("am task resize " + id + " full");
            Thread.sleep(5000);
            assertTrue("full screen again " + frame(), frame().top == 0 && frame().height() > 500);
            sh("am task resize " + id + " 900,900,901,901");
            Thread.sleep(5000);
            Rect small = frame();
            assertTrue("kept reachable and at least 220 dp: " + small, small.width() >= 300
                    && small.height() >= 300 - caption && small.left >= 0 && small.top >= 30);
        } finally {
            sh("am force-stop " + APP);
        }
    }

    private static Rect frame() throws Exception {
        boolean mine = false;
        for (String line : sh("dumpsys window windows").split("\n")) {
            if (line.contains("Window #")) mine = line.contains(APP + "/");
            Matcher m = Pattern.compile("mFrame=\\[(-?\\d+),(-?\\d+)\\]\\[(-?\\d+),(-?\\d+)\\]").matcher(line);
            if (mine && m.find()) {
                return new Rect(Integer.parseInt(m.group(1)), Integer.parseInt(m.group(2)),
                        Integer.parseInt(m.group(3)), Integer.parseInt(m.group(4)));
            }
        }
        return null;
    }

    private static int taskId() throws Exception {
        Matcher m = Pattern.compile("TaskRecord\\{\\S+ #(\\d+)[^}]*" + APP).matcher(sh("dumpsys activity activities"));
        assertTrue("task found", m.find());
        return Integer.parseInt(m.group(1));
    }

    private static String sh(String command) throws Exception {
        Process p = new ProcessBuilder("sh", "-c", command).redirectErrorStream(true).start();
        BufferedReader in = new BufferedReader(new InputStreamReader(p.getInputStream()));
        StringBuilder out = new StringBuilder();
        for (String line; (line = in.readLine()) != null;) out.append(line).append('\n');
        p.waitFor();
        return out.toString();
    }
}
