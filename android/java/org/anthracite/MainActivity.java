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

/** The one screen: a surface the program draws on, and what the finger does there. */
public final class MainActivity extends Activity implements SurfaceHolder.Callback {
    /** A length of the desktop on the screen of a phone, in dp, until the interface has a scale of its own. */
    private static final float DP_PER_PIXEL = 0.8f;
    /** How far the finger goes for one notch of the wheel, in pixels of the program. */
    private static final int NOTCH = 40;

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
        // A surface of a fixed size is not told of a new size of the view: it would only be stretched over it.
        view.addOnLayoutChangeListener((changed, l, t, r, b, wasL, wasT, wasR, wasB) -> {
            if (r - l != wasR - wasL || b - t != wasB - wasT) {
                view.post(() -> view.getHolder().setFixedSize(surfaceWidth(), surfaceHeight()));
            }
        });
        view.setOnTouchListener((touched, event) -> touch(event));
        setContentView(view);
        view.requestFocus();
    }

    /** The program goes on behind the other apps, as it does behind other windows. */
    @Override
    public void onBackPressed() {
        moveTaskToBack(true);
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

    private float scale() {
        return getResources().getDisplayMetrics().density * DP_PER_PIXEL;
    }

    private int surfaceWidth() {
        return Math.max(1, Math.round(view.getWidth() / scale()));
    }

    private int surfaceHeight() {
        return Math.max(1, Math.round(view.getHeight() / scale()));
    }

    @Override
    public void surfaceCreated(SurfaceHolder holder) {}

    /** The screen makes the surface larger by the scale: the program draws fewer pixels than there are. */
    @Override
    public void surfaceChanged(SurfaceHolder holder, int format, int width, int height) {
        int w = surfaceWidth();
        int h = surfaceHeight();
        if (width != w || height != h) {
            holder.setFixedSize(w, h);
        } else {
            given = link.give(holder.getSurface(), w, h);
        }
    }

    @Override
    public void surfaceDestroyed(SurfaceHolder holder) {
        if (given) {
            given = false;
            link.takeBack();
        }
    }

    // ---- The finger ----

    private float downX;
    private float downY;
    /** Where the last notch was, while the finger moves the page. */
    private float notchY;
    private boolean moves;

    /** A touch is a press where the finger went down; a finger that goes on moves the page as a wheel does. */
    private boolean touch(MotionEvent event) {
        float scale = scale();
        int x = Math.round(event.getX() / scale);
        int y = Math.round(event.getY() / scale);
        switch (event.getActionMasked()) {
            case MotionEvent.ACTION_DOWN:
                downX = event.getX();
                downY = event.getY();
                notchY = downY;
                moves = false;
                link.tell(Link.MOVE, x, y);
                return true;
            case MotionEvent.ACTION_MOVE:
                int slop = ViewConfiguration.get(this).getScaledTouchSlop();
                moves = moves || Math.hypot(event.getX() - downX, event.getY() - downY) > slop;
                if (moves) {
                    notches(event.getY(), NOTCH * scale);
                }
                return true;
            case MotionEvent.ACTION_UP:
                if (!moves) {
                    int pressX = Math.round(downX / scale);
                    int pressY = Math.round(downY / scale);
                    link.tell(Link.DOWN, pressX, pressY);
                    link.tell(Link.UP, pressX, pressY);
                }
                return true;
            default:
                return true;
        }
    }

    /** The page follows the finger: down is a wheel that turns up. */
    private void notches(float to, float notch) {
        float scale = scale();
        int x = Math.round(downX / scale);
        int y = Math.round(downY / scale);
        for (; to - notchY >= notch; notchY += notch) {
            link.tell(Link.WHEEL_UP, x, y);
        }
        for (; notchY - to >= notch; notchY -= notch) {
            link.tell(Link.WHEEL_DOWN, x, y);
        }
    }
}
