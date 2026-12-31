package com.jbr.selftest.tests;

import android.os.IBinder;
import android.os.ServiceManager;
import android.os.storage.StorageManager;

import static com.jbr.selftest.JbrCheck.assertTrue;

/** AC271: allocateBytes may drop cached data. Nothing here deletes a cache of the device. */
public class Ac271Tests {
    public void testServiceAnswers() throws Exception {
        Class<?> stub = Class.forName("android.content.pm.IPackageManager$Stub");
        Object pm = stub.getMethod("asInterface", IBinder.class).invoke(null, ServiceManager.getService("package"));
        // 0 bytes wanted: installd has nothing to do
        Class.forName("android.content.pm.IPackageManager").getMethod("jbrFreeCaches", long.class).invoke(pm, 0L);
    }

    public void testMoreThanDataHolds() throws Exception {
        StorageManager sm = StorageManager.class.getConstructor(android.os.Looper.class).newInstance((Object) null);
        try {
            StorageManager.class.getMethod("allocateBytes", java.util.UUID.class, long.class)
                    .invoke(sm, null, Long.MAX_VALUE);
            assertTrue("IOException expected", false);
        } catch (java.lang.reflect.InvocationTargetException e) {
            assertTrue(String.valueOf(e.getCause()), e.getCause() instanceof java.io.IOException);
        }
    }
}
