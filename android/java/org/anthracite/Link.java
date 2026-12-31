package org.anthracite;

import android.os.Handler;
import android.os.Looper;
import android.os.ParcelFileDescriptor;
import android.system.ErrnoException;
import android.system.Os;
import android.system.OsConstants;
import android.util.Log;
import android.view.Surface;
import java.io.DataInputStream;
import java.io.FileDescriptor;
import java.io.FileInputStream;
import java.io.IOException;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.nio.charset.StandardCharsets;

/**
 * The sockets to the program: messages of four numbers go over the first (src/win_android/android_message.sats), windows
 * over the second, texts both ways over the third (src/os_android/java_side.sats). Used by the main thread alone, but for
 * the thread that reads what the program asks.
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
    static final int REST = 9;
    static final int FRONT = 10;
    static final int FOLDER = 11;
    static final int EDIT = 12;
    static final int KEY = 13;
    static final int PASTE = 14;
    static final int TOUCH_DOWN = 15;
    static final int TOUCH_MOVE = 16;
    static final int TOUCH_UP = 17;
    static final int TOUCH_TWO = 18;
    static final int TOUCH_LOST = 19;
    static final int TOUCH_RULES = 20;
    static final int BACK = 21;

    /** What is held with a key, in the number of the key. */
    static final int WITH_SHIFT = 1 << 16;
    static final int WITH_CTRL = 1 << 17;
    static final int WITH_ALT = 1 << 18;

    static final int ASK_LINK = 1;
    static final int ASK_FOLDER = 2;
    static final int ASK_FIELD = 3;
    static final int ASK_KEYBOARD = 4;
    static final int ASK_COPY = 5;
    static final int ASK_PASTE = 6;
    static final int ASK_BEHIND = 7;

    /** Does on the main thread what the program asks. */
    interface Asked {
        void asked(int what, byte[] text);
    }

    private static final int MESSAGE_BYTES = 16;
    /** The longest text the program takes (src/os_android/java_side.sats BROUGHT_MAX). */
    private static final int TEXT_BYTES_MAX = 1 << 24;

    private final FileDescriptor messages = new FileDescriptor();
    private final ParcelFileDescriptor windows;
    private final FileDescriptor texts = new FileDescriptor();
    private final ByteBuffer message = ByteBuffer.allocateDirect(MESSAGE_BYTES).order(ByteOrder.nativeOrder());

    /** Makes them, and tells the program by its environment which descriptors its ends are. */
    Link() throws ErrnoException, IOException {
        int whole = OsConstants.SOCK_SEQPACKET;
        Os.setenv("ANTHRACITE_ANDROID_MESSAGES", Integer.toString(pair(whole, messages).detachFd()), true);
        FileDescriptor here = new FileDescriptor();
        Os.setenv("ANTHRACITE_ANDROID_WINDOWS", Integer.toString(pair(whole, here).detachFd()), true);
        windows = ParcelFileDescriptor.dup(here);
        Os.close(here);
        Os.setenv("ANTHRACITE_ANDROID_TEXTS", Integer.toString(pair(OsConstants.SOCK_STREAM, texts).detachFd()), true);
    }

    /** A pair of sockets; the end for the program is given back. */
    private static ParcelFileDescriptor pair(int kind, FileDescriptor here) throws ErrnoException, IOException {
        FileDescriptor there = new FileDescriptor();
        Os.socketpair(OsConstants.AF_UNIX, kind, 0, here, there);
        ParcelFileDescriptor given = ParcelFileDescriptor.dup(there);
        Os.close(there);
        return given;
    }

    /** From now on what the program asks is done there. */
    void listen(Asked asked) {
        Handler main = new Handler(Looper.getMainLooper());
        Thread reader = new Thread(() -> {
            try (DataInputStream in = new DataInputStream(new FileInputStream(texts))) {
                byte[] head = new byte[8];
                while (true) {
                    in.readFully(head);
                    ByteBuffer numbers = ByteBuffer.wrap(head).order(ByteOrder.nativeOrder());
                    int what = numbers.getInt();
                    byte[] bytes = new byte[numbers.getInt()];
                    in.readFully(bytes);
                    main.post(() -> asked.asked(what, bytes));
                }
            } catch (IOException ended) {
                Log.i("anthracite", "event=android_asks status=ended");
            }
        }, "anthracite-asks");
        reader.setDaemon(true);
        reader.start();
    }

    /** False when the program has ended. */
    boolean tell(int what, int x, int y) {
        return tell(what, x, y, 0);
    }

    /** The last number is how long the text of the message is, or what else its kind has there. */
    boolean tell(int what, int x, int y, int last) {
        message.clear();
        message.putInt(what).putInt(x).putInt(y).putInt(last).flip();
        try {
            return Os.write(messages, message) == MESSAGE_BYTES;
        } catch (ErrnoException | IOException gone) {
            return false;
        }
    }

    /** The message goes first: the program reads the text when it comes to it, so a long one never waits for nobody. */
    boolean tell(int what, String text) {
        return tell(what, text.getBytes(StandardCharsets.UTF_8));
    }

    boolean tell(int what, byte[] bytes) {
        if (bytes.length > TEXT_BYTES_MAX || !tell(what, 0, 0, bytes.length)) {
            return false;
        }
        try {
            for (int sent = 0; sent < bytes.length; ) {
                sent += Os.write(texts, bytes, sent, bytes.length - sent);
            }
            return true;
        } catch (ErrnoException | IOException gone) {
            return false;
        }
    }

    /** The program draws into the surface from now on. */
    boolean give(Surface surface, int width, int height, int density) {
        return Native.give(windows.getFd(), surface) != 0 && tell(SURFACE, width, height, density);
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
