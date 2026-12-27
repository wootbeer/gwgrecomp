package io.github.wootbeer.gwgrecomp;

import android.annotation.SuppressLint;
import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.PixelFormat;
import android.graphics.PorterDuff;
import android.os.Handler;
import android.os.Looper;
import android.util.Log;
import android.view.MotionEvent;
import android.view.SurfaceHolder;
import android.view.SurfaceView;

import java.util.function.IntConsumer;

/**
 * The on-screen touch controls, laid over the game's surface. They live in native code
 * (android/jni/gwg_touch.cpp, on top of descore's touch module; their settings in the touch
 * settings dialog, GameActivity); this view forwards touches to it and draws the controls it reports, a
 * flat translucent gray. From ortarecomp's Android build (and Sin and Punishment's before it), by
 * the same author.
 *
 * While the game runs, every touch comes here, finger by finger, so the game window beneath never
 * sees it (SDL would turn it into mouse clicks). The controls hide while a gamepad is connected,
 * as the Touch controls setting says, and while the in-game menu is open, which takes the taps.
 *
 * A SurfaceView of its own, layered just above the game's (setZOrderMediaOverlay), rather than a
 * plain view: in BattleTanx a drawing view over SDL's SurfaceView made the window composite over
 * the whole game, and its navigation bar backdrop then showed as a black strip across the bottom.
 */
public class TouchControlsView extends SurfaceView implements SurfaceHolder.Callback {
    private static final int FLOATS_PER_SHAPE = 7;
    private static final int POLL_MS = 250;

    private final Handler handler = new Handler(Looper.getMainLooper());
    private final Paint fill = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint edge = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint label = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final float[] shapes = new float[FLOATS_PER_SHAPE * 64];
    private final String[] labels = new String[32];
    /** The settings (GameActivity's dialog): mode 0 auto, 1 always, 2 off; size step; opacity %. */
    private int mode;
    private int sizeStep = 2;
    private int opacity = 30;

    private boolean active;
    private boolean menuOpen;
    /** The current gesture began on the open menu: a tap for it when the finger lifts. */
    private boolean menuGesture;
    /** Opens what was chosen in the menu for us (GameActivity): 1 touch settings, 2 chat. */
    private IntConsumer onMenuRequest;
    private boolean gamepadConnected;
    /** On Auto with a gamepad: the screen was touched since the gamepad was last used. */
    private boolean touchedSince;
    private boolean redrawPosted;
    private boolean laidOut;
    private boolean surfaceReady;
    /** The current gesture began while the game took input, so it is ours to the end. */
    private boolean tracking;
    /** Run when the game starts taking input (after the launcher, where settings may change). */
    private Runnable onGameStarted;

    private final Runnable poll = new Runnable() {
        @Override
        public void run() {
            refresh();
            handler.postDelayed(this, POLL_MS);
        }
    };

    private void refresh() {
        int state = nativePoll();
        boolean nowActive = (state & 1) != 0;
        boolean nowMenu = (state & 2) != 0;
        if (nowMenu != menuOpen) {
            menuOpen = nowMenu;
            if (menuOpen) {
                nativeReleaseAll("the menu opened"); // opened under a finger: nothing stays held
            }
            redraw();
        }
        if (nowActive != active) {
            if (active && !nowActive) {
                nativeReleaseAll("the game paused"); // paused under a finger: nothing stays held
            }
            active = nowActive;
            if (active && onGameStarted != null) {
                onGameStarted.run();
            }
            redraw();
        }
        int request = nativeMenuRequest();
        if (request != 0 && onMenuRequest != null) {
            onMenuRequest.accept(request);
        }
    }

    void setOnMenuRequest(IntConsumer action) {
        onMenuRequest = action;
    }

    /** The phone's Back: opens the in-game menu, or goes back in it. False: there is none. */
    boolean menuBack() {
        boolean handled = nativeMenuBack();
        refresh();
        return handled;
    }

    public TouchControlsView(Context context) {
        super(context);
        getHolder().setFormat(PixelFormat.TRANSLUCENT);
        getHolder().addCallback(this);
        setZOrderMediaOverlay(true);
        fill.setStyle(Paint.Style.FILL);
        edge.setStyle(Paint.Style.STROKE);
        label.setTextAlign(Paint.Align.CENTER);
        label.setFakeBoldText(true);
    }

    void setOnGameStarted(Runnable action) {
        onGameStarted = action;
    }

    /** The game takes input: its touch controls are in use (not the launcher before it). */
    boolean isGameActive() {
        return active;
    }

    /** New settings: lays the controls out again with them. */
    void setSettings(int mode, int sizeStep, int opacity) {
        if (laidOut && mode == this.mode && sizeStep == this.sizeStep && opacity == this.opacity) {
            return; // nothing new: a finger on a stick keeps it
        }
        this.mode = mode;
        this.sizeStep = sizeStep;
        this.opacity = opacity;
        relayout();
    }

    /** Whether a gamepad is connected (a handheld's built-in one too). */
    void setGamepadConnected(boolean connected) {
        if (connected == gamepadConnected) {
            return;
        }
        gamepadConnected = connected;
        touchedSince = false;
        nativeSetGamepadConnected(connected);
        redraw();
    }

    /** The gamepad was used (a button, or a stick pushed): on Auto the controls hide again. */
    void gamepadUsed() {
        if (touchedSince) {
            touchedSince = false;
            nativeSetGamepadConnected(gamepadConnected);
            redraw();
        }
    }

    private void relayout() {
        if (getWidth() <= 0 || getHeight() <= 0) {
            return;
        }
        nativeLayout(getWidth(), getHeight(), getResources().getDisplayMetrics().density,
                mode, sizeStep, opacity);
        if (!laidOut) {
            laidOut = true;
            nativeSetGamepadConnected(gamepadConnected && !touchedSince);
        }
        redraw();
    }

    @Override
    protected void onAttachedToWindow() {
        super.onAttachedToWindow();
        handler.post(poll);
    }

    @Override
    protected void onDetachedFromWindow() {
        handler.removeCallbacks(poll);
        super.onDetachedFromWindow();
    }

    @Override
    protected void onSizeChanged(int w, int h, int oldw, int oldh) {
        super.onSizeChanged(w, h, oldw, oldh);
        // The sticks are near the edges, where Android takes a sideways thumb for its Back
        // gesture and then cancels every finger, the other stick's too.
        setSystemGestureExclusionRects(
                java.util.Collections.singletonList(new android.graphics.Rect(0, 0, w, h)));
        relayout();
    }

    @Override
    public void surfaceCreated(SurfaceHolder holder) {
        Log.i("gwgrecomp", "overlay surface created");
        surfaceReady = true;
        redraw();
    }

    @Override
    public void surfaceChanged(SurfaceHolder holder, int format, int width, int height) {
        Log.i("gwgrecomp", "overlay surface changed to " + width + "x" + height);
        redraw();
    }

    @Override
    public void surfaceDestroyed(SurfaceHolder holder) {
        Log.i("gwgrecomp", "overlay surface destroyed");
        surfaceReady = false;
    }

    /** Draws at the next frame: a finger moves more often than that, and drawing takes a while. */
    private void redrawSoon() {
        if (!redrawPosted) {
            redrawPosted = true;
            postOnAnimation(() -> {
                redrawPosted = false;
                redraw();
            });
        }
    }

    /** Draws the buttons into this view's surface (cleared when they are hidden). */
    private void redraw() {
        if (!surfaceReady) {
            return;
        }
        Canvas canvas = getHolder().lockHardwareCanvas();
        if (canvas == null) {
            Log.i("gwgrecomp", "overlay: no canvas to draw on");
            return;
        }
        try {
            canvas.drawColor(0, PorterDuff.Mode.CLEAR);
            if (active && laidOut && !menuOpen) {
                drawControls(canvas);
            }
        } finally {
            getHolder().unlockCanvasAndPost(canvas);
        }
    }

    private void drawControls(Canvas canvas) {
        int count = nativeGetShapes(shapes);
        for (int i = 0; i < count; i++) {
            int o = i * FLOATS_PER_SHAPE;
            int kind = (int) shapes[o];
            int button = (int) shapes[o + 1];
            float x = shapes[o + 2], y = shapes[o + 3], w = shapes[o + 4], h = shapes[o + 5];
            float alpha = shapes[o + 6];
            fill.setARGB(Math.round(alpha * 255), 179, 179, 179);
            if (kind == 1) {
                canvas.drawCircle(x, y, w, fill);
                continue;
            }
            canvas.drawRect(x, y, x + w, y + h, fill);
            if (button >= 0) {
                edge.setARGB(Math.round(Math.min(1.0f, alpha * 2.5f) * 255), 200, 255, 120);
                edge.setStrokeWidth(Math.max(2.0f, getHeight() * 0.003f));
                canvas.drawRect(x, y, x + w, y + h, edge);
            }
            if (button >= 0 && button < labels.length) {
                if (labels[button] == null) {
                    labels[button] = nativeButtonLabel(button);
                }
                label.setARGB(Math.round(Math.min(1.0f, alpha * 3.0f) * 255), 255, 255, 255);
                label.setTextSize(Math.min(h * 0.5f, w * 0.26f));
                canvas.drawText(labels[button], x + w * 0.5f,
                        y + h * 0.5f - (label.descent() + label.ascent()) * 0.5f, label);
            }
        }
    }

    @SuppressLint("ClickableViewAccessibility")
    @Override
    public boolean onTouchEvent(MotionEvent event) {
        int action = event.getActionMasked();
        if (action == MotionEvent.ACTION_DOWN) {
            tracking = active && laidOut;
            menuGesture = tracking && (nativePoll() & 2) != 0;
        }
        if (!tracking) {
            return false; // to the game beneath, for its menus
        }
        if (action == MotionEvent.ACTION_UP || action == MotionEvent.ACTION_CANCEL) {
            tracking = false;
        }
        if (menuGesture || menuOpen) {
            if (menuGesture && action == MotionEvent.ACTION_UP && getWidth() > 0 && getHeight() > 0) {
                nativeMenuTap(event.getX() / getWidth(), event.getY() / getHeight());
                handler.postDelayed(this::refresh, 60); // the menu takes it within a frame or two
            }
            return true;
        }
        if (!active) {
            return true; // a menu opened during the gesture; its fingers were let go
        }

        // On Auto a handheld's own gamepad hides the controls; a touch brings them back until the
        // gamepad is used again. This first one only shows them.
        if (action == MotionEvent.ACTION_DOWN && mode == 0 && gamepadConnected && !touchedSince) {
            touchedSince = true;
            nativeSetGamepadConnected(false);
            redraw();
            return true;
        }

        boolean buttons = false;
        if (action == MotionEvent.ACTION_CANCEL) {
            nativeReleaseAll("Android took the touch (a system gesture)");
            buttons = true;
        } else {
            int first = (action == MotionEvent.ACTION_POINTER_DOWN
                    || action == MotionEvent.ACTION_POINTER_UP) ? event.getActionIndex() : 0;
            int count = (action == MotionEvent.ACTION_MOVE) ? event.getPointerCount() : 1;
            for (int i = first; i < count + first; i++) {
                int result = nativeTouch(action, event.getPointerId(i), event.getX(i), event.getY(i));
                buttons |= (result & 4) != 0;
            }
        }
        if (buttons) {
            redrawSoon();
            if (action != MotionEvent.ACTION_MOVE) {
                refresh(); // MENU opens the menu
            }
        }
        return true;
    }

    private static native void nativeLayout(int width, int height, float density, int mode,
            int sizeStep, int opacity);
    private static native int nativeTouch(int action, int pointerId, float x, float y);
    private static native void nativeReleaseAll(String reason);
    private static native void nativeSetGamepadConnected(boolean connected);
    private static native int nativeGetShapes(float[] out);
    private static native String nativeButtonLabel(int button);
    private static native int nativePoll();
    /** config.ini's [Touch]: {mode (0 auto, 1 always, 2 off), size step, opacity %}. */
    static native int[] nativeTouchSettings(String userDirectory);
    private static native boolean nativeMenuBack();
    private static native void nativeMenuTap(float x, float y);
    private static native int nativeMenuRequest();
    static native String nativeSendChat(String text);
    static native void nativeSaveTouchSettings(String userDirectory, int mode, int sizeStep,
            int opacity);
}
