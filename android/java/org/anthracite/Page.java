package org.anthracite;

import android.content.Context;
import android.view.KeyEvent;
import android.view.SurfaceView;
import android.view.inputmethod.EditorInfo;
import android.view.inputmethod.InputConnection;

/** What the program draws on, and where the keyboard writes. */
final class Page extends SurfaceView {
    final Typing typing;

    Page(Context context, Link link) {
        super(context);
        typing = new Typing(this, link);
        setFocusable(true);
        setFocusableInTouchMode(true);
    }

    @Override
    public boolean onCheckIsTextEditor() {
        return true;
    }

    @Override
    public InputConnection onCreateInputConnection(EditorInfo info) {
        return typing.connection(info);
    }

    @Override
    public boolean onKeyDown(int code, KeyEvent event) {
        return typing.pressed(code, event) || super.onKeyDown(code, event);
    }
}
