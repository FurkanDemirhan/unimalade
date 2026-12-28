package com.jbr.selftest.tests;

import android.content.pm.ActivityInfo;
import android.graphics.Rect;
import android.os.Parcel;
import android.os.SystemProperties;

import java.io.BufferedReader;
import java.io.InputStreamReader;
import java.util.ArrayList;
import java.util.List;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

import static com.jbr.selftest.JbrCheck.assertEquals;
import static com.jbr.selftest.JbrCheck.assertTrue;
import static com.jbr.selftest.JbrCheck.skip;

/**
 * jbr [AC251]: window frames, maximize, minimize, close and split screen, through "am task window" (root or shell).
 * With persist.sys.jbr_windows off only that nothing happens; with it on the whole round, with two apps.
 */
public class Ac251Tests {
    private static final String A = "com.android.settings";
    private static final String B = "com.android.calculator2";

    public void testResizeableTravels() {
        ActivityInfo info = new ActivityInfo();
        assertTrue("resizeable unless the manifest says no", resizeable(info));
        set(info, false);
        assertTrue("copied", !resizeable(new ActivityInfo(info)));
        info.packageName = info.name = "x";
        info.applicationInfo = new android.content.pm.ApplicationInfo();
        Parcel p = Parcel.obtain();
        info.writeToParcel(p, 0);
        p.setDataPosition(0);
        assertTrue("parcelled", !resizeable(ActivityInfo.CREATOR.createFromParcel(p)));
        p.recycle();
    }

    public void testFramesAndSplit() throws Exception {
        boolean on = SystemProperties.getBoolean("persist.sys.jbr_windows", false);
        sh("am force-stop " + A);
        sh("am force-stop " + B);
        sh("am start -n " + A + "/.Settings");
        if (!waitFor(A + "/")) skip("am not allowed here");
        try {
            sh("settings put system jbr_taskbar 1");   // "Always": this screen may be a phone's; undone in finally
            sh("am task window -1 window");
            Thread.sleep(6000);
            if (!on) {
                assertEquals("switch off: no frame", 0, frames("JbrFrame").size());
                return;
            }
            List<Rect> caption = frames("JbrFrame " + taskId(A) + ":98");
            assertEquals("caption", 1, caption.size());
            Rect app = frames(A + "/").get(0);
            assertEquals("app under its caption", caption.get(0).bottom, app.top);
            assertEquals("as wide", caption.get(0).width(), app.width());
            assertEquals("left border", app.left, frames("JbrFrame " + taskId(A) + ":93").get(0).right);
            assertEquals("bottom border", app.bottom, frames("JbrFrame " + taskId(A) + ":95").get(0).top);
            List<Rect> bar = frames("JbrTaskbar");
            assertEquals("taskbar", 1, bar.size());

            sh("am task window -1 maximize");
            Thread.sleep(6000);
            Rect max = frames(A + "/").get(0);
            assertTrue("maximized " + max, max.left == 0 && max.width() > app.width() && max.height() > app.height());
            assertEquals("above the taskbar", bar.get(0).top, max.bottom);
            sh("am task window -1 maximize");
            Thread.sleep(6000);
            assertEquals("restored", app, frames(A + "/").get(0));

            sh("am task window -1 minimize");
            Thread.sleep(6000);
            assertEquals("minimized: no caption", 0, frames("JbrFrame").size());

            sh("am start -n " + A + "/.Settings");
            Thread.sleep(6000);
            assertEquals("back in its window", app, frames(A + "/").get(0));
            sh("am task window -1 full");
            Thread.sleep(6000);
            assertEquals("full screen: no frame", 0, frames("JbrFrame").size());

            sh("am start -n " + B + "/.Calculator");
            assertTrue("second app", waitFor(B + "/"));
            sh("am task window -1 split");
            Thread.sleep(8000);
            assertEquals("the other half asks for an app", 1, frames("JbrFrame chooser").size());
            sh("am start -n " + A + "/.Settings");
            Thread.sleep(8000);
            assertEquals("chosen", 0, frames("JbrFrame chooser").size());
            assertEquals("divider", 1, frames("JbrFrame divider").size());
            Rect d = frames("JbrFrame divider").get(0);
            Rect one = frames(B + "/").get(0), two = frames(A + "/").get(0);
            assertTrue("halves beside the divider " + one + d + two, !Rect.intersects(one, two)
                    && !Rect.intersects(one, d) && !Rect.intersects(two, d));
            assertEquals("chosen one first", d.width() > d.height() ? d.top : d.left,
                    d.width() > d.height() ? one.bottom : one.right);

            sh("am task window -1 close");
            Thread.sleep(8000);
            assertEquals("one half left: full screen again", 0, frames("JbrFrame").size());
            Rect full = frames(A + "/").get(0);
            assertEquals("full width", 0, full.left);
            assertEquals("to the top", 0, full.top);
        } finally {
            sh("settings put system jbr_taskbar 0");
            sh("am force-stop " + A);
            sh("am force-stop " + B);
        }
    }

    private static boolean resizeable(ActivityInfo info) {
        try {
            return ActivityInfo.class.getField("jbrResizeable").getBoolean(info);
        } catch (Exception e) {
            throw new AssertionError(e);
        }
    }

    private static void set(ActivityInfo info, boolean value) {
        try {
            ActivityInfo.class.getField("jbrResizeable").setBoolean(info, value);
        } catch (Exception e) {
            throw new AssertionError(e);
        }
    }

    private static boolean waitFor(String window) throws Exception {
        for (int i = 0; i < 30; i++) {   // a cold start in the simulator takes a while
            Thread.sleep(2000);
            if (!frames(window).isEmpty()) {
                Thread.sleep(3000);
                return true;
            }
        }
        return false;
    }

    /** Frames of the windows on screen whose title contains a text. */
    private static List<Rect> frames(String title) throws Exception {
        List<Rect> out = new ArrayList<Rect>();
        boolean mine = false, seen = false;
        Rect frame = null;
        for (String line : (sh("dumpsys window windows") + "\n  Window #").split("\n")) {
            if (line.contains("Window #")) {
                if (mine && seen && frame != null) out.add(frame);
                mine = line.contains(title);
                seen = false;
                frame = null;
            }
            Matcher m = Pattern.compile("mFrame=\\[(-?\\d+),(-?\\d+)\\]\\[(-?\\d+),(-?\\d+)\\]").matcher(line);
            if (m.find()) {
                frame = new Rect(Integer.parseInt(m.group(1)), Integer.parseInt(m.group(2)),
                        Integer.parseInt(m.group(3)), Integer.parseInt(m.group(4)));
            }
            if (line.contains("isReadyForDisplay()=true")) seen = true;
        }
        return out;
    }

    private static int taskId(String app) throws Exception {
        Matcher m = Pattern.compile("TaskRecord\\{\\S+ #(\\d+)[^}]*" + app).matcher(sh("dumpsys activity activities"));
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
