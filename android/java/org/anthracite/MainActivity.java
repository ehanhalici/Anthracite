package org.anthracite;

import android.app.Activity;
import android.content.ActivityNotFoundException;
import android.content.ClipData;
import android.content.ClipboardManager;
import android.content.Intent;
import android.net.Uri;
import android.os.Bundle;
import android.util.Log;
import android.view.MotionEvent;
import android.view.SurfaceHolder;
import android.view.ViewConfiguration;
import android.widget.Toast;
import java.nio.charset.StandardCharsets;

/** The one screen: a surface the program draws on, and what the fingers do there. */
public final class MainActivity extends Activity implements SurfaceHolder.Callback {
    private Link link;
    private Folders folders;
    private Page view;
    private boolean given;

    @Override
    protected void onCreate(Bundle state) {
        super.onCreate(state);
        link = Program.started(getApplicationContext());
        folders = new Folders(this, link, state);
        view = new Page(this, link);
        Program.shown(this::asked);
        view.getHolder().addCallback(this);
        view.setOnTouchListener((touched, event) -> touch(event));
        setContentView(view);
        view.requestFocus();
    }

    /** The program closes what is open last; with nothing left it asks to go behind the other apps. */
    @Override
    public void onBackPressed() {
        link.tell(Link.BACK, 0, 0);
    }

    // ---- The program among the others ----

    /** Android may end the program from here on without another word. */
    @Override
    protected void onPause() {
        link.tell(Link.REST, 0, 0);
        super.onPause();
    }

    @Override
    protected void onResume() {
        super.onResume();
        link.tell(Link.FRONT, 0, 0);
    }

    @Override
    protected void onSaveInstanceState(Bundle state) {
        super.onSaveInstanceState(state);
        folders.keep(state);
    }

    // ---- What the program asks ----

    private void asked(int what, byte[] text) {
        switch (what) {
            case Link.ASK_LINK:
                open(new String(text, StandardCharsets.UTF_8));
                break;
            case Link.ASK_FOLDER:
                folders.ask(new String(text, StandardCharsets.UTF_8));
                break;
            case Link.ASK_FIELD:
                view.typing.shown(text);
                break;
            case Link.ASK_KEYBOARD:
                view.typing.up();
                break;
            case Link.ASK_COPY:
                copy(new String(text, StandardCharsets.UTF_8));
                break;
            case Link.ASK_PASTE:
                link.tell(Link.PASTE, clipboard());
                break;
            case Link.ASK_BEHIND:
                moveTaskToBack(true);
                break;
            default:
                Log.w("anthracite", "event=android_ask status=rejected what=" + what);
        }
    }

    private void open(String address) {
        try {
            startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse(address)));
        } catch (ActivityNotFoundException | SecurityException none) {
            Toast.makeText(this, "Bu bağlantıyı açacak bir uygulama yok.", Toast.LENGTH_LONG).show();
        }
    }

    private void copy(String text) {
        try {
            getSystemService(ClipboardManager.class).setPrimaryClip(ClipData.newPlainText("Anthracite", text));
        } catch (RuntimeException tooLong) {
            // Android hands a clip from one program to another in one piece of at most a megabyte
            Log.w("anthracite", "event=clipboard_copy status=failed chars=" + text.length());
            Toast.makeText(this, "Bu kadar uzun bir metin panoya sığmıyor.", Toast.LENGTH_LONG).show();
        }
    }

    /** Empty when there is no text in it. */
    private String clipboard() {
        ClipData clip = getSystemService(ClipboardManager.class).getPrimaryClip();
        CharSequence text = clip == null || clip.getItemCount() == 0 ? null : clip.getItemAt(0).coerceToText(this);
        return text == null ? "" : text.toString();
    }

    @Override
    protected void onActivityResult(int request, int result, Intent answer) {
        if (request == Folders.ALLOW) {
            folders.answered();
        } else if (request == Folders.CHOOSE && result == RESULT_OK) {
            folders.chosen(answer);
        }
    }

    @Override
    public void onRequestPermissionsResult(int request, String[] permissions, int[] results) {
        if (request == Folders.ALLOW) {
            folders.answered();
        }
    }

    // ---- The surface ----

    /** The pixels of the screen in one of the program, which is a dp, in 64ths: how the program takes it. */
    private int density() {
        return Math.round(getResources().getDisplayMetrics().density * 64);
    }

    private float scale() {
        return density() / 64f;
    }

    @Override
    public void surfaceCreated(SurfaceHolder holder) {}

    @Override
    public void surfaceChanged(SurfaceHolder holder, int format, int width, int height) {
        given = link.give(holder.getSurface(), width, height, density());
    }

    @Override
    public void surfaceDestroyed(SurfaceHolder holder) {
        if (given) {
            given = false;
            link.takeBack();
        }
    }

    // ---- The fingers ----

    /** What a finger means is found by the program (src/win/touch.sats): it is told where each touch is, and when. */
    private boolean touch(MotionEvent event) {
        float scale = scale();
        int x = Math.round(event.getX() / scale);
        int y = Math.round(event.getY() / scale);
        int at = (int) (event.getEventTime() & Integer.MAX_VALUE);
        switch (event.getActionMasked()) {
            case MotionEvent.ACTION_DOWN:
                ViewConfiguration rules = ViewConfiguration.get(this);
                int slop = Math.max(1, Math.round(rules.getScaledTouchSlop() / scale));
                link.tell(Link.TOUCH_RULES, slop, ViewConfiguration.getLongPressTimeout());
                return link.tell(Link.TOUCH_DOWN, x, y, at);
            case MotionEvent.ACTION_POINTER_DOWN:
            case MotionEvent.ACTION_MOVE:
                if (event.getPointerCount() == 1) {
                    link.tell(Link.TOUCH_MOVE, x, y, at);
                } else {
                    double apart = Math.hypot(event.getX(1) - event.getX(0), event.getY(1) - event.getY(0));
                    link.tell(Link.TOUCH_TWO, (int) Math.round(apart / scale), 0, at);
                }
                return true;
            case MotionEvent.ACTION_UP:
                link.tell(Link.TOUCH_UP, x, y, at);
                return true;
            case MotionEvent.ACTION_CANCEL:
                link.tell(Link.TOUCH_LOST, x, y, at);
                return true;
            default:
                return true;
        }
    }
}
