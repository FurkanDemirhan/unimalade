package com.jbr.selftest.tests;

import android.graphics.SurfaceTexture;
import android.media.MediaCodec;
import android.media.MediaFormat;
import android.view.Surface;

import static com.jbr.selftest.JbrCheck.*;

/** AC246: getOutputBuffer(int) is null while the codec draws on a Surface (LibreTube, media3). */
public class SurfaceDecoderTests {
    public void testNoBufferWithSurface() throws Exception {
        MediaCodec c = MediaCodec.createByCodecName("OMX.google.h264.decoder");
        SurfaceTexture t = new SurfaceTexture(0);
        Surface s = new Surface(t);
        try {
            c.configure(MediaFormat.createVideoFormat("video/avc", 320, 240), s, null, 0);
            c.start();
            assertEquals(null, c.getOutputBuffer(0));
            c.stop();
        } finally {
            c.release(); s.release(); t.release();
        }
    }
}
