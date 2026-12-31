package org.anthracite;

import android.content.Context;
import android.os.Build;
import android.text.Editable;
import android.text.InputType;
import android.text.Selection;
import android.text.SpannableStringBuilder;
import android.view.KeyEvent;
import android.view.View;
import android.view.inputmethod.BaseInputConnection;
import android.view.inputmethod.EditorInfo;
import android.view.inputmethod.InputConnection;
import android.view.inputmethod.InputMethodManager;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.nio.charset.StandardCharsets;

/**
 * The keyboard on the screen. It works on a copy of the text around the caret, which the program shows (src/win/text_field.sats);
 * what it changes there is told as one change of that copy, with the number of the showing it is of. The program answers only when
 * its text is not what the copy says.
 */
final class Typing {
    private static final int NOWHERE = 0;
    private static final int NOTE = 1;
    private static final int HEAD_BYTES = 16;
    private static final int EDIT_HEAD_BYTES = 20;

    private final View view;
    private final Link link;
    private final InputMethodManager keyboard;

    private final Editable text = new SpannableStringBuilder();
    private int kind = NOWHERE;
    private int turn;
    /** The copy as the program has it. */
    private String told = "";
    private int toldAnchor;
    private int toldCaret;

    Typing(View view, Link link) {
        this.view = view;
        this.link = link;
        keyboard = (InputMethodManager) view.getContext().getSystemService(Context.INPUT_METHOD_SERVICE);
    }

    // ---- What the program shows ----

    void shown(byte[] bytes) {
        ByteBuffer numbers = ByteBuffer.wrap(bytes).order(ByteOrder.nativeOrder());
        int was = kind;
        kind = numbers.getInt();
        turn = numbers.getInt();
        int anchor = HEAD_BYTES + numbers.getInt();
        int caret = HEAD_BYTES + numbers.getInt();
        String now = decoded(bytes, bytes.length);
        boolean same = was == kind && now.contentEquals(text);
        BaseInputConnection.removeComposingSpans(text);
        if (!same) {
            text.replace(0, text.length(), now);
        }
        Selection.setSelection(text, decoded(bytes, anchor).length(), decoded(bytes, caret).length());
        remember();
        if (kind == NOWHERE) {
            keyboard.hideSoftInputFromWindow(view.getWindowToken(), 0);
        }
        if (same) {
            keyboard.updateSelection(view, toldAnchor, toldCaret, -1, -1);
        } else {
            keyboard.restartInput(view);
        }
    }

    private static String decoded(byte[] bytes, int end) {
        return new String(bytes, HEAD_BYTES, end - HEAD_BYTES, StandardCharsets.UTF_8);
    }

    private void remember() {
        told = text.toString();
        toldAnchor = Selection.getSelectionStart(text);
        toldCaret = Selection.getSelectionEnd(text);
    }

    void up() {
        if (kind != NOWHERE) {
            view.requestFocus();
            keyboard.showSoftInput(view, 0);
        }
    }

    // ---- What the keyboard does ----

    InputConnection connection(EditorInfo info) {
        if (kind == NOWHERE) {
            return null;
        }
        int options = EditorInfo.IME_FLAG_NO_FULLSCREEN | EditorInfo.IME_FLAG_NO_EXTRACT_UI;
        if (kind == NOTE) {
            info.inputType = InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_FLAG_MULTI_LINE
                | InputType.TYPE_TEXT_FLAG_CAP_SENTENCES | InputType.TYPE_TEXT_FLAG_AUTO_CORRECT;
            info.imeOptions = options | EditorInfo.IME_FLAG_NO_ENTER_ACTION | EditorInfo.IME_ACTION_NONE;
        } else {
            info.inputType = InputType.TYPE_CLASS_TEXT;
            info.imeOptions = options | EditorInfo.IME_ACTION_DONE;
        }
        info.initialSelStart = toldAnchor;
        info.initialSelEnd = toldCaret;
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            info.setInitialSurroundingText(text);
        }
        return new Connection();
    }

    private final class Connection extends BaseInputConnection {
        /** How many changes that belong together are open. */
        private int open;

        Connection() {
            super(view, true);
        }

        @Override
        public Editable getEditable() {
            return text;
        }

        @Override
        public boolean beginBatchEdit() {
            open++;
            return true;
        }

        @Override
        public boolean endBatchEdit() {
            if (open > 0) {
                open--;
            }
            changed();
            return open > 0;
        }

        private boolean changed() {
            if (open == 0) {
                tell();
            }
            return true;
        }

        @Override
        public boolean setSelection(int start, int end) {
            return super.setSelection(start, end) && changed();
        }

        @Override
        public boolean setComposingRegion(int start, int end) {
            return super.setComposingRegion(start, end) && changed();
        }

        @Override
        public boolean finishComposingText() {
            return super.finishComposingText() && changed();
        }

        /** At the start of the copy nothing is there to take away, but it can be before it: then it is the key. */
        @Override
        public boolean deleteSurroundingText(int before, int after) {
            boolean isKey = before > 0 && Selection.getSelectionEnd(text) == 0 && Selection.getSelectionStart(text) == 0;
            if (isKey) {
                key(KeyEvent.KEYCODE_DEL, 0);
            }
            return super.deleteSurroundingText(isKey ? 0 : before, after);
        }

        @Override
        public boolean performEditorAction(int action) {
            key(KeyEvent.KEYCODE_ENTER, 0);
            return true;
        }

        @Override
        public boolean performContextMenuAction(int id) {
            if (id == android.R.id.selectAll) {
                key(KeyEvent.KEYCODE_A, Link.WITH_CTRL);
            } else if (id == android.R.id.copy) {
                key(KeyEvent.KEYCODE_C, Link.WITH_CTRL);
            } else if (id == android.R.id.cut) {
                key(KeyEvent.KEYCODE_X, Link.WITH_CTRL);
            } else if (id == android.R.id.paste || id == android.R.id.pasteAsPlainText) {
                key(KeyEvent.KEYCODE_V, Link.WITH_CTRL);
            } else {
                return false;
            }
            return true;
        }
    }

    private void key(int code, int held) {
        link.tell(Link.KEY, code | held, 0);
    }

    /** Tells what is other in the copy than the program has it. */
    private void tell() {
        String now = text.toString();
        int anchor = Selection.getSelectionStart(text);
        int caret = Selection.getSelectionEnd(text);
        if (anchor < 0 || caret < 0) {
            return;
        }
        if (anchor != toldAnchor || caret != toldCaret || !now.equals(told)) {
            // not past the caret: of two equal characters side by side the one before it is the new one
            int most = now.equals(told) ? now.length() : Math.min(toldAnchor, toldCaret);
            int before = sameBefore(now, most);
            int after = sameAfter(now, before);
            edit(before, told.length() - after, now, now.length() - after, anchor, caret);
            remember();
        }
        keyboard.updateSelection(view, anchor, caret,
            BaseInputConnection.getComposingSpanStart(text), BaseInputConnection.getComposingSpanEnd(text));
    }

    private int sameBefore(String now, int most) {
        int end = Math.min(most, Math.min(now.length(), told.length()));
        int n = 0;
        while (n < end && now.charAt(n) == told.charAt(n)) {
            n++;
        }
        return n > 0 && Character.isHighSurrogate(now.charAt(n - 1)) ? n - 1 : n;
    }

    private int sameAfter(String now, int before) {
        int end = Math.min(now.length(), told.length()) - before;
        int n = 0;
        while (n < end && now.charAt(now.length() - 1 - n) == told.charAt(told.length() - 1 - n)) {
            n++;
        }
        return n > 0 && Character.isLowSurrogate(now.charAt(now.length() - n)) ? n - 1 : n;
    }

    /** told from start to finish is now from start to end. */
    private void edit(int start, int finish, String now, int end, int anchor, int caret) {
        byte[] typed = now.substring(start, end).getBytes(StandardCharsets.UTF_8);
        ByteBuffer whole = ByteBuffer.allocate(EDIT_HEAD_BYTES + typed.length).order(ByteOrder.nativeOrder());
        whole.putInt(turn).putInt(bytesTo(told, start)).putInt(bytesTo(told, finish));
        whole.putInt(bytesTo(now, anchor)).putInt(bytesTo(now, caret)).put(typed);
        link.tell(Link.EDIT, whole.array());
    }

    private static int bytesTo(String text, int end) {
        return text.substring(0, end).getBytes(StandardCharsets.UTF_8).length;
    }

    // ---- Keys ----

    /** A key of a real keyboard, or one the keyboard on the screen sends as such. False when it is the system's. */
    boolean pressed(int code, KeyEvent event) {
        if (event.isSystem() || KeyEvent.isModifierKey(code)) {
            return false;
        }
        int held = (event.isShiftPressed() ? Link.WITH_SHIFT : 0) | (event.isCtrlPressed() ? Link.WITH_CTRL : 0)
            | (event.isAltPressed() ? Link.WITH_ALT : 0);
        // an accent that waits for its letter has a sign of its own, and types nothing alone
        link.tell(Link.KEY, code | held, Math.max(0, event.getUnicodeChar()));
        return true;
    }
}
