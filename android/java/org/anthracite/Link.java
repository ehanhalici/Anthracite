package org.anthracite;

import android.os.ParcelFileDescriptor;
import android.system.ErrnoException;
import android.system.Os;
import android.system.OsConstants;
import android.view.Surface;
import java.io.FileDescriptor;
import java.io.IOException;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;

/**
 * The two sockets to the program: messages of four numbers go over the one (src/win_android/android_message.sats),
 * windows over the other. Used by the main thread alone.
 */
final class Link {
    static final int SURFACE = 1;
    static final int SURFACE_GONE = 2;
    static final int MOVE = 3;
    static final int DOWN = 4;
    static final int UP = 5;
    static final int WHEEL_UP = 6;
    static final int WHEEL_DOWN = 7;
    static final int CLOSE = 8;

    private static final int MESSAGE_BYTES = 16;

    private final FileDescriptor messages = new FileDescriptor();
    private final ParcelFileDescriptor windows;
    private final ByteBuffer message = ByteBuffer.allocateDirect(MESSAGE_BYTES).order(ByteOrder.nativeOrder());

    /** Makes both, and tells the program by its environment which descriptors its ends are. */
    Link() throws ErrnoException, IOException {
        Os.setenv("ANTHRACITE_ANDROID_MESSAGES", Integer.toString(pair(messages).detachFd()), true);
        FileDescriptor here = new FileDescriptor();
        Os.setenv("ANTHRACITE_ANDROID_WINDOWS", Integer.toString(pair(here).detachFd()), true);
        windows = ParcelFileDescriptor.dup(here);
        Os.close(here);
    }

    /** A pair of sockets that keep each message whole; the end for the program is given back. */
    private static ParcelFileDescriptor pair(FileDescriptor here) throws ErrnoException, IOException {
        FileDescriptor there = new FileDescriptor();
        Os.socketpair(OsConstants.AF_UNIX, OsConstants.SOCK_SEQPACKET, 0, here, there);
        ParcelFileDescriptor given = ParcelFileDescriptor.dup(there);
        Os.close(there);
        return given;
    }

    /** False when the program has ended. */
    boolean tell(int what, int x, int y) {
        message.clear();
        message.putInt(what).putInt(x).putInt(y).putInt(0).flip();
        try {
            return Os.write(messages, message) == MESSAGE_BYTES;
        } catch (ErrnoException | IOException gone) {
            return false;
        }
    }

    /** The program draws into the surface from now on. */
    boolean give(Surface surface, int width, int height) {
        return Native.give(windows.getFd(), surface) != 0 && tell(SURFACE, width, height);
    }

    /** Comes back when the program draws into the surface no more. */
    void takeBack() {
        if (!tell(SURFACE_GONE, 0, 0)) {
            return;
        }
        message.clear();
        try {
            Os.read(messages, message);
        } catch (ErrnoException | IOException gone) {
            // the program has ended, and draws no more either
        }
    }
}
