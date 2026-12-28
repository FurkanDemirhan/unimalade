package com.jbr.selftest.tests;

import android.os.Binder;
import android.os.IBinder;
import android.os.Parcel;

import static com.jbr.selftest.JbrCheck.*;

/** AC255: shrinking a Parcel that holds binders freed its object list twice (the process aborted). */
public class Ac255ParcelTests {
    public void testEmptiedParcelWithBinder() {
        for (int i = 0; i < 100; i++) {
            Parcel p = Parcel.obtain();
            p.writeStrongBinder(new Binder());
            p.setDataSize(0);
            p.recycle();
        }
    }

    public void testWriteAfterShrinking() {
        IBinder[] b = new IBinder[8];
        for (int i = 0; i < b.length; i++) b[i] = new Binder();
        Parcel p = Parcel.obtain();
        for (IBinder x : b) p.writeStrongBinder(x);
        int one = p.dataSize() / b.length;
        for (int keep = 0; keep < 3; keep++) {
            p.setDataSize(keep * one);
            p.setDataPosition(keep * one);
            for (int i = keep; i < b.length; i++) p.writeStrongBinder(b[i]);
            p.setDataPosition(0);
            for (IBinder x : b) assertSame("binder, " + keep + " kept", x, p.readStrongBinder());
        }
        p.recycle();
    }
}
