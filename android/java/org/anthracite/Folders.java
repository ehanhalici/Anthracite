package org.anthracite;

import android.Manifest;
import android.app.Activity;
import android.content.ActivityNotFoundException;
import android.content.Context;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.os.Environment;
import android.provider.DocumentsContract;
import android.provider.Settings;
import android.widget.Toast;

/**
 * The folder of the notes in the storage all apps share. The program works with paths, so it needs the right to every file
 * there: "all files access" on Android 11 and later, the storage permission before.
 */
final class Folders {
    static final int CHOOSE = 1;
    static final int ALLOW = 2;

    /** What the paths of the storage all apps share begin with. */
    static final String SHARED = "/storage/";

    private static final String STORAGE = "com.android.externalstorage.documents";

    private final Activity activity;
    private final Link link;
    /** The folder to open once the user let the program in; empty for one yet to be chosen. */
    private String wanted = "";

    private static final String WANTED = "wanted_folder";

    /** The state is that of an app Android ended while the user was asked, or null. */
    Folders(Activity activity, Link link, Bundle state) {
        this.activity = activity;
        this.link = link;
        if (state != null) {
            wanted = state.getString(WANTED, "");
        }
    }

    void keep(Bundle state) {
        state.putString(WANTED, wanted);
    }

    static boolean allowed(Context context) {
        return Build.VERSION.SDK_INT >= Build.VERSION_CODES.R
                ? Environment.isExternalStorageManager()
                : context.checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) == PackageManager.PERMISSION_GRANTED;
    }

    /** The user chooses a folder, or lets the program into the one at the path. */
    void ask(String folder) {
        wanted = folder;
        if (allowed(activity)) {
            goOn();
        } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            allowAllFiles();
        } else {
            activity.requestPermissions(new String[] {Manifest.permission.WRITE_EXTERNAL_STORAGE}, ALLOW);
        }
    }

    private void allowAllFiles() {
        Uri app = Uri.fromParts("package", activity.getPackageName(), null);
        try {
            activity.startActivityForResult(new Intent(Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION, app), ALLOW);
        } catch (ActivityNotFoundException none) {
            activity.startActivityForResult(new Intent(Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION), ALLOW);
        }
    }

    /** The user has answered. */
    void answered() {
        if (allowed(activity)) {
            goOn();
        } else {
            say("İzin verilmedi: ortak depolamadaki notlar açılamaz.");
        }
    }

    private void goOn() {
        if (!wanted.isEmpty()) {
            link.tell(Link.FOLDER, wanted);
            return;
        }
        try {
            activity.startActivityForResult(choice(), CHOOSE);
        } catch (ActivityNotFoundException none) {
            say("Bu telefonda klasör seçici yok.");
        }
    }

    /** The window of Android to choose a folder with, at the documents of the phone: Android 8 hides its own storage there. */
    private static Intent choice() {
        return new Intent(Intent.ACTION_OPEN_DOCUMENT_TREE)
                .putExtra("android.content.extra.SHOW_ADVANCED", true)
                .putExtra(DocumentsContract.EXTRA_INITIAL_URI, DocumentsContract.buildDocumentUri(STORAGE, "primary:Documents"));
    }

    void chosen(Intent answer) {
        String path = answer == null || answer.getData() == null ? null : path(answer.getData());
        if (path == null) {
            say("Bu klasör açılamaz: telefonun kendi depolamasından bir klasör seçin.");
        } else {
            link.tell(Link.FOLDER, path);
        }
    }

    /** The path of a folder of the storage: its document is named "volume:folder". Null for one of an app or a cloud. */
    private static String path(Uri tree) {
        if (!STORAGE.equals(tree.getAuthority())) {
            return null;
        }
        String document = DocumentsContract.getTreeDocumentId(tree);
        int colon = document.indexOf(':');
        if (colon < 0) {
            return null;
        }
        String volume = document.substring(0, colon);
        String root = "primary".equals(volume) ? Environment.getExternalStorageDirectory().getPath()
                : "home".equals(volume) ? Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOCUMENTS).getPath()
                : SHARED + volume;
        String below = document.substring(colon + 1);
        return below.isEmpty() ? root : root + "/" + below;
    }

    private void say(String words) {
        Toast.makeText(activity, words, Toast.LENGTH_LONG).show();
    }
}
