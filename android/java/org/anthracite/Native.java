package org.anthracite;

import android.view.Surface;

/** What the program has for Java to call (src/win_android/android_entry.dats). */
final class Native {
    static {
        System.loadLibrary("anthracite");
    }

    private Native() {}

    /** The whole run of the program; the exit status. */
    static native int run();

    /** Puts the window of the surface into the socket of that number; not 0 when it went out. */
    static native int give(int windows, Surface surface);
}
