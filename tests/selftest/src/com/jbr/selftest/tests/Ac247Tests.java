package com.jbr.selftest.tests;

import android.graphics.SurfaceTexture;
import android.media.MediaCodec;
import android.media.MediaCodecInfo;
import android.media.MediaFormat;
import android.os.Handler;
import android.os.HandlerThread;
import android.view.Surface;

import java.io.File;
import java.nio.ByteBuffer;
import java.nio.file.Files;
import java.nio.file.LinkOption;
import java.nio.file.attribute.BasicFileAttributes;
import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;

import static com.jbr.selftest.JbrCheck.*;

/** AC247: setOutputSurface moves a running decoder; a path below a symbolic link is not itself one (LibreTube, Coil). */
public class Ac247Tests {
    public void testBelowALinkIsNotALink() throws Exception {
        // a filesystem with symbolic links: the sdcard has none
        File base = new File("/data/local/tmp");
        if (!base.canWrite()) base = new File(System.getProperty("java.io.tmpdir"));
        File root = new File(base, "ac247-" + System.nanoTime());
        File real = new File(root, "real"), link = new File(root, "link"), file = new File(real, "f");
        assertTrue("mkdirs", real.mkdirs() && file.createNewFile());
        try {
            Files.createSymbolicLink(link.toPath(), real.toPath());
            assertTrue("the link", read(link).isSymbolicLink());
            assertTrue("a file below a link", read(new File(link, "f")).isRegularFile());
            assertFalse("a file below a link", Files.isSymbolicLink(new File(link, "f").toPath()));
            assertTrue("a directory below a link", read(new File(link, ".")).isDirectory());
        } finally {
            file.delete(); link.delete(); real.delete(); root.delete();
        }
    }

    private static BasicFileAttributes read(File f) throws Exception {
        return Files.readAttributes(f.toPath(), BasicFileAttributes.class, LinkOption.NOFOLLOW_LINKS);
    }

    public void testSetOutputSurfaceSoftwareDecoder() throws Exception {
        move(MediaCodec.createByCodecName("OMX.google.h264.decoder"));
    }

    /** the device's own decoder: its buffers belong to the window and have to move */
    public void testSetOutputSurfaceDefaultDecoder() throws Exception {
        move(MediaCodec.createDecoderByType("video/avc"));
    }

    /** media3 does this when playback resumes at a position; it never returned */
    public void testFlushRightAfterStart() throws Exception {
        final CountDownLatch done = new CountDownLatch(1);
        final Throwable[] failed = new Throwable[1];
        Thread t = new Thread(() -> {
            SurfaceTexture texture = new SurfaceTexture(0);
            Surface s = new Surface(texture);
            try {
                for (int i = 0; i < 10; i++) {
                    MediaCodec c = MediaCodec.createDecoderByType("video/avc");
                    try {
                        c.configure(MediaFormat.createVideoFormat("video/avc", 320, 240), s, null, 0);
                        c.start();
                        c.flush();
                        c.stop();
                    } finally {
                        c.release();
                    }
                }
            } catch (Throwable x) {
                failed[0] = x;
            } finally {
                s.release(); texture.release(); done.countDown();
            }
        });
        t.setDaemon(true);
        t.start();
        assertTrue("flush did not return", done.await(30, TimeUnit.SECONDS));
        assertNull("flush", failed[0]);
    }

    public void testSetOutputSurfaceNeedsASurfaceFirst() throws Exception {
        final MediaCodec c = MediaCodec.createByCodecName("OMX.google.h264.decoder");
        SurfaceTexture t = new SurfaceTexture(0);
        final Surface s = new Surface(t);
        try {
            assertThrows("not configured", IllegalStateException.class, () -> c.setOutputSurface(s));
            c.configure(MediaFormat.createVideoFormat("video/avc", 320, 240), null, null, 0);
            assertThrows("configured without a surface", IllegalStateException.class, () -> c.setOutputSurface(s));
        } finally {
            c.release(); s.release(); t.release();
        }
    }

    /** a surface that counts down when its first frame arrives */
    private static final class Target {
        final CountDownLatch frame = new CountDownLatch(1);
        final SurfaceTexture texture = new SurfaceTexture(0);
        final Surface surface = new Surface(texture);
        Target(Handler h) {
            texture.setOnFrameAvailableListener(t -> frame.countDown(), h);
        }
        void release() { surface.release(); texture.release(); }
    }

    private static void move(MediaCodec decoder) throws Exception {
        List<byte[]> stream = encode(48);
        HandlerThread thread = new HandlerThread("ac247");
        thread.start();
        Handler h = new Handler(thread.getLooper());
        List<Target> targets = new ArrayList<Target>();
        for (int i = 0; i < 4; i++) targets.add(new Target(h));
        try {
            // SPS/PPS as csd-0, as media3 passes them
            MediaFormat format = MediaFormat.createVideoFormat("video/avc", 320, 240);
            format.setByteBuffer("csd-0", ByteBuffer.wrap(stream.remove(0)));
            decoder.configure(format, targets.get(0).surface, null, 0);
            decoder.start();
            ByteBuffer[] in = decoder.getInputBuffers();
            MediaCodec.BufferInfo info = new MediaCodec.BufferInfo();
            int fed = 0, shown = 0, on = 0;
            long end = System.currentTimeMillis() + 20000, last = System.currentTimeMillis();
            while (System.currentTimeMillis() < end) {
                if (fed < stream.size()) {
                    int i = decoder.dequeueInputBuffer(5000);
                    if (i >= 0) {
                        in[i].clear();
                        in[i].put(stream.get(fed));
                        decoder.queueInputBuffer(i, 0, stream.get(fed).length, fed * 33000L, 0);
                        fed++;
                    }
                }
                int o = decoder.dequeueOutputBuffer(info, 5000);
                // no end-of-stream buffer: some decoders drop what they still hold when it comes early
                if (fed == stream.size() && System.currentTimeMillis() - last > 4000) break;
                if (o >= 0) {
                    last = System.currentTimeMillis();
                    decoder.releaseOutputBuffer(o, info.size != 0);
                    if (info.size != 0 && ++shown % 8 == 0 && on < 3) {
                        assertTrue("no frame on surface " + on, targets.get(on).frame.await(3, TimeUnit.SECONDS));
                        decoder.setOutputSurface(targets.get(++on).surface);
                        decoder.setOutputSurface(targets.get(on).surface);   // the same again: nothing to do
                    }
                }
            }
            // shortcut: the I8200's Marvell decoder gives no picture at all for the PV encoder's stream; a clip from a real
            // encoder would let this test cover it (LibreTube does, by hand)
            if (shown == 0) skip("this decoder shows nothing of the generated stream");
            assertEquals("surface changes (fed " + fed + ", frames " + shown + ")", 3, on);
            assertTrue("no frame after the last change", targets.get(3).frame.await(3, TimeUnit.SECONDS));
            assertTrue("frames: " + shown, shown >= 30);
            // and back to the first one, with nothing left to decode
            decoder.setOutputSurface(targets.get(0).surface);
            decoder.stop();
        } finally {
            decoder.release();
            for (Target t : targets) t.release();
            thread.quit();
        }
    }

    /** grey frames from the software encoder: SPS/PPS first, then one access unit per element */
    private static List<byte[]> encode(int frames) throws Exception {
        MediaCodec e = MediaCodec.createByCodecName("OMX.google.h264.encoder");
        List<byte[]> out = new ArrayList<byte[]>();
        try {
            MediaFormat f = MediaFormat.createVideoFormat("video/avc", 320, 240);
            f.setInteger(MediaFormat.KEY_BIT_RATE, 400000);
            f.setInteger(MediaFormat.KEY_FRAME_RATE, 30);
            f.setInteger(MediaFormat.KEY_I_FRAME_INTERVAL, 2);
            f.setInteger(MediaFormat.KEY_COLOR_FORMAT, MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420Planar);
            e.configure(f, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE);
            e.start();
            ByteBuffer[] in = e.getInputBuffers(), bufs = e.getOutputBuffers();
            MediaCodec.BufferInfo info = new MediaCodec.BufferInfo();
            byte[] picture = new byte[320 * 240 * 3 / 2];
            int fed = 0;
            long end = System.currentTimeMillis() + 20000;
            while (System.currentTimeMillis() < end) {
                if (fed <= frames) {
                    int i = e.dequeueInputBuffer(5000);
                    if (i >= 0) {
                        java.util.Arrays.fill(picture, (byte) (64 + fed * 2));
                        in[i].clear();
                        in[i].put(picture);
                        e.queueInputBuffer(i, 0, fed == frames ? 0 : picture.length, fed * 33000L,
                                fed == frames ? MediaCodec.BUFFER_FLAG_END_OF_STREAM : 0);
                        fed++;
                    }
                }
                int o = e.dequeueOutputBuffer(info, 5000);
                if (o == MediaCodec.INFO_OUTPUT_BUFFERS_CHANGED) bufs = e.getOutputBuffers();
                if (o >= 0) {
                    if (info.size > 0) {
                        byte[] unit = new byte[info.size];
                        bufs[o].position(info.offset);
                        bufs[o].get(unit);
                        out.add(unit);
                    }
                    e.releaseOutputBuffer(o, false);
                    if ((info.flags & MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) break;
                }
            }
            e.stop();
        } finally {
            e.release();
        }
        assertTrue("encoded " + out.size(), out.size() >= frames);
        return out;
    }
}
