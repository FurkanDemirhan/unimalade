package com.jbr.selftest.tests;

import android.app.SharedElementCallback;
import android.bluetooth.BluetoothAdapter;
import android.bluetooth.BluetoothDevice;
import android.bluetooth.le.AdvertisingSet;
import android.bluetooth.le.AdvertisingSetCallback;
import android.bluetooth.le.BluetoothLeAdvertiser;
import android.content.Context;
import android.content.pm.PackageInstaller;
import android.content.res.ColorStateList;
import android.content.res.Resources;
import android.media.AudioRecord;
import android.media.AudioTrack;
import android.media.MediaCodec;
import android.media.MediaCodecInfo;
import android.media.MediaExtractor;
import android.media.MediaPlayer;
import android.media.MediaRecorder;
import android.media.audiofx.AudioEffect;
import android.net.wifi.p2p.WifiP2pManager;
import android.os.Build;
import android.os.Environment;
import android.os.Handler;
import android.os.Looper;
import android.provider.ContactsContract;
import android.se.omapi.SEService;
import android.view.autofill.AutofillManager;

import java.io.IOException;
import java.lang.reflect.Constructor;
import java.lang.reflect.Field;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.Executor;
import java.util.concurrent.TimeUnit;

import static com.jbr.selftest.JbrCheck.*;

/** AC255: compat answers that Android 10 never gives (null, or no callback at all). */
public class Ac255StubTests {
    private static final class Done extends RuntimeException { }

    private static Context context() throws Exception {
        if (Looper.getMainLooper() == null) mainLooper();
        Class<?> at = Class.forName("android.app.ActivityThread");
        return (Context) at.getMethod("getSystemContext").invoke(at.getMethod("systemMain").invoke(null));
    }

    /** app_process has no main looper, and an earlier test may have given this thread another one */
    private static void mainLooper() throws Exception {
        if (Looper.myLooper() == null) { Looper.prepareMainLooper(); return; }
        final CountDownLatch ready = new CountDownLatch(1);
        Thread main = new Thread("main looper for tests") {
            public void run() {
                Looper.prepareMainLooper();
                ready.countDown();
                Looper.loop();
            }
        };
        main.setDaemon(true);
        main.start();
        ready.await();
    }

    /** runs the main looper here when this thread owns it, else waits for its owner */
    private static void await(String what, CountDownLatch l) throws Exception {
        if (Looper.getMainLooper() == Looper.myLooper()) {
            new Handler(Looper.myLooper()).postDelayed(new Runnable() { public void run() { throw new Done(); } }, 500);
            try { Looper.loop(); } catch (Done d) { }
        }
        assertTrue(what, l.await(3, TimeUnit.SECONDS));
    }

    private static <T> T bare(Class<T> c) throws Exception {
        Class<?> u = Class.forName("sun.misc.Unsafe");
        for (Field f : u.getDeclaredFields()) {
            if (f.getType() == u) {
                f.setAccessible(true);
                return c.cast(u.getMethod("allocateInstance", Class.class).invoke(f.get(null), c));
            }
        }
        throw new AssertionError("no Unsafe");
    }

    public void testStringsAndUrisThatWereNull() {
        assertNotNull("BASE_OS", Build.VERSION.BASE_OS);
        assertNotNull("SECURITY_PATCH", Build.VERSION.SECURITY_PATCH);
        assertEquals("Audiobooks", Environment.DIRECTORY_AUDIOBOOKS);
        assertEquals("Screenshots", Environment.DIRECTORY_SCREENSHOTS);
        assertNotNull("directory", ContactsContract.Directory.ENTERPRISE_CONTENT_URI);
        assertNotNull("email", ContactsContract.CommonDataKinds.Email.ENTERPRISE_CONTENT_LOOKUP_URI);
        assertNotNull("effect", AudioEffect.EFFECT_TYPE_LOUDNESS_ENHANCER);
    }

    public void testObjectsThatWereNull() throws Exception {
        assertEquals("", bare(PackageInstaller.SessionInfo.class).getStagedSessionErrorMessage());
        assertEquals("algorithms", 0, bare(AutofillManager.class).getAvailableFieldClassificationAlgorithms().size());
        assertNotNull("format", new MediaCodecInfo.CodecCapabilities().getDefaultFormat());
        Constructor<MediaCodec.CodecException> c = MediaCodec.CodecException.class.getDeclaredConstructor();
        c.setAccessible(true);
        assertEquals("", c.newInstance().getDiagnosticInfo());
        Resources r = context().getResources();
        assertNotNull("colors", ColorStateList.createFromXml(r, r.getXml(android.R.color.primary_text_dark), null));
    }

    public void testMetricsAreNotNull() throws Exception {
        context();
        assertNotNull("codec", bare(MediaCodec.class).getMetrics());
        assertNotNull("track", bare(AudioTrack.class).getMetrics());
        assertNotNull("record", bare(AudioRecord.class).getMetrics());
        assertNotNull("player", new MediaPlayer().getMetrics());
        assertNotNull("recorder", new MediaRecorder().getMetrics());
        assertNotNull("extractor", new MediaExtractor().getMetrics());
    }

    public void testL2capThrows() throws Exception {
        final BluetoothAdapter a = bare(BluetoothAdapter.class);
        final BluetoothDevice d = bare(BluetoothDevice.class);
        assertThrows("listen", IOException.class, new Block() { public void run() throws Throwable { a.listenUsingL2capChannel(); } });
        assertThrows("listen insecure", IOException.class, new Block() { public void run() throws Throwable { a.listenUsingInsecureL2capChannel(); } });
        assertThrows("connect", IOException.class, new Block() { public void run() throws Throwable { d.createL2capChannel(25); } });
        assertThrows("connect insecure", IOException.class, new Block() { public void run() throws Throwable { d.createInsecureL2capChannel(25); } });
    }

    public void testSharedElementsReady() {
        final boolean[] ready = new boolean[1];
        new SharedElementCallback() { }.onSharedElementsArrived(null, null, new SharedElementCallback.OnSharedElementsReadyListener() {
            public void onSharedElementsReady() { ready[0] = true; }
        });
        assertTrue("told", ready[0]);
    }

    public void testSecureElementServiceConnects() throws Exception {
        final CountDownLatch l = new CountDownLatch(1);
        SEService s = new SEService(context(), new Executor() { public void execute(Runnable r) { r.run(); } },
                new SEService.OnConnectedListener() { public void onConnected() { l.countDown(); } });
        await("onConnected", l);
        assertTrue("connected", s.isConnected());
        assertNotNull("version", s.getVersion());
        assertEquals("readers", 0, s.getReaders().length);
        s.shutdown();
    }

    public void testAdvertisingSetAnswers() throws Exception {
        context();
        final CountDownLatch l = new CountDownLatch(1);
        final int[] status = new int[1];
        bare(BluetoothLeAdvertiser.class).startAdvertisingSet(null, null, null, null, null, new AdvertisingSetCallback() {
            public void onAdvertisingSetStarted(AdvertisingSet set, int power, int s) { status[0] = s; l.countDown(); }
        });
        await("onAdvertisingSetStarted", l);
        assertEquals("status", AdvertisingSetCallback.ADVERTISE_FAILED_FEATURE_UNSUPPORTED, status[0]);
    }

    public void testP2pGroupWithConfigAnswers() throws Exception {
        context();
        final CountDownLatch l = new CountDownLatch(1);
        bare(WifiP2pManager.class).createGroup(null, null, new WifiP2pManager.ActionListener() {
            public void onSuccess() { }
            public void onFailure(int reason) { l.countDown(); }
        });
        await("onFailure", l);
    }
}
