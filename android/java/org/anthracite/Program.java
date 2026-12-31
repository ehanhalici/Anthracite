package org.anthracite;

import android.content.Context;
import android.os.Build;
import android.os.ParcelFileDescriptor;
import android.system.ErrnoException;
import android.system.Os;
import android.util.Log;
import java.io.BufferedReader;
import java.io.File;
import java.io.FileInputStream;
import java.io.IOException;
import java.io.InputStreamReader;
import java.nio.charset.StandardCharsets;

/** The program on its own thread. There is one in a process, and the process ends with it. */
final class Program {
    private static final String TAG = "anthracite";
    /** What the main thread of a program has on Linux. */
    private static final long STACK_BYTES = 8L << 20;

    private static Link link;
    private static Link.Asked shown;

    private Program() {}

    /** Starts it the first time; the link to it. */
    static Link started(Context context) {
        if (link == null) {
            try {
                logged();
                placed(context);
                link = new Link();
                link.listen((what, text) -> shown.asked(what, text));
            } catch (ErrnoException | IOException failure) {
                throw new IllegalStateException(failure);
            }
            new Thread(null, () -> System.exit(Native.run()), TAG, STACK_BYTES).start();
        }
        return link;
    }

    /** What the program asks is done by the screen shown last. */
    static void shown(Link.Asked asked) {
        shown = asked;
    }

    /** Where the program finds its settings and its notes: the folder of the app, which no other one reads. */
    private static void placed(Context context) throws ErrnoException, IOException {
        File home = context.getFilesDir();
        Os.setenv("HOME", home.getPath(), true);
        Os.setenv("TMPDIR", context.getCacheDir().getPath(), true);
        Os.setenv("ANTHRACITE_CONFIG_DIR", folder(home, "settings"), true);
        Os.setenv("ANTHRACITE_ANDROID_NOTES", folder(home, "notes"), true);
        Os.setenv("ANTHRACITE_ANDROID_COPIES", folder(home, "unsaved"), true);
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            // An older Android ends the program at the first of these calls (src/os_linux/files_place.sats).
            Os.setenv("ANTHRACITE_ANDROID_NUMBERED_CALLS", "1", true);
        }
        if (!Folders.allowed(context)) {
            Os.setenv("ANTHRACITE_ANDROID_REFUSED", Folders.SHARED, true);
        }
    }

    private static String folder(File parent, String name) throws IOException {
        File made = new File(parent, name);
        if (!made.isDirectory() && !made.mkdirs()) {
            throw new IOException("cannot make " + made);
        }
        return made.getPath();
    }

    /** What the program writes goes to the log of Android. */
    private static void logged() throws ErrnoException, IOException {
        ParcelFileDescriptor[] pipe = ParcelFileDescriptor.createPipe();
        Os.dup2(pipe[1].getFileDescriptor(), 1);
        Os.dup2(pipe[1].getFileDescriptor(), 2);
        pipe[1].close();
        Thread reader = new Thread(() -> {
            try (BufferedReader lines = new BufferedReader(new InputStreamReader(
                    new FileInputStream(pipe[0].getFileDescriptor()), StandardCharsets.UTF_8))) {
                for (String line = lines.readLine(); line != null; line = lines.readLine()) {
                    Log.i(TAG, line);
                }
            } catch (IOException ended) {
                Log.w(TAG, "event=log status=ended", ended);
            }
        }, "anthracite-log");
        reader.setDaemon(true);
        reader.start();
    }
}
