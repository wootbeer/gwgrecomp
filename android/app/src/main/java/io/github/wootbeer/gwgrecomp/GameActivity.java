package io.github.wootbeer.gwgrecomp;

import android.app.AlertDialog;
import android.widget.Toast;
import android.widget.EditText;
import android.view.inputmethod.EditorInfo;
import android.text.InputFilter;
import android.content.Context;
import android.hardware.input.InputManager;
import android.os.Bundle;
import android.view.InputDevice;
import android.view.KeyEvent;
import android.view.MotionEvent;
import android.view.View;
import android.view.ViewGroup;
import android.widget.LinearLayout;
import android.widget.RadioButton;
import android.widget.RadioGroup;
import android.widget.SeekBar;
import android.widget.TextView;

import java.io.File;

import org.libsdl.app.SDLActivity;

/**
 * The game: ModernGekko's runner (libmain.so, with Dolphin's core and SDL linked in) through
 * SDL's SDLActivity, with the touch controls (TouchControlsView) over it. SetupActivity has put
 * the game, Dolphin's Sys data and our default settings in the app's storage before this starts.
 * The runner shows the launcher first (--launcher: Play and the settings pages, the same as the
 * desktop launcher's), then the game. Back, the system bars and the overlay work as in
 * ortarecomp's activity.
 */
public class GameActivity extends SDLActivity implements InputManager.InputDeviceListener {
    private TouchControlsView touchControls;

    /**
     * Called by the launcher (ModernGekko's tools/gpu_driver.cpp) with a file the player picked
     * for Advanced > GPU driver: installs it into driversDir (GpuDriverInstaller). Answers
     * "ok:NAME" or "error:WHY".
     */
    public static String gpuDriverInstall(String driversDir, String uri) {
        try {
            if (mSingleton == null) {
                return "error:the app is not ready";
            }
            return "ok:" + GpuDriverInstaller.install(mSingleton, new File(driversDir),
                    android.net.Uri.parse(uri));
        } catch (Exception e) {
            android.util.Log.w("gwgrecomp", "GPU driver not installed", e);
            String why = e.getMessage();
            return "error:" + (why != null ? why : e.toString());
        }
    }

    /**
     * Called by the launcher with a song the player picked (Sound > Songs): copies it into
     * folder. Answers "ok:NAME" or "error:WHY".
     */
    public static String songInstall(String folder, String uri) {
        try {
            if (mSingleton == null) {
                return "error:the app is not ready";
            }
            return "ok:" + SongInstaller.install(mSingleton, new File(folder),
                    android.net.Uri.parse(uri));
        } catch (Exception e) {
            android.util.Log.w("gwgrecomp", "song not added", e);
            String why = e.getMessage();
            return "error:" + (why != null ? why : e.toString());
        }
    }

    /**
     * Called by the launcher with a texture pack the player picked (Display > Textures): unpacks
     * it into folder. Answers "ok:NAME" or "error:WHY".
     */
    public static String texturePackInstall(String folder, String uri) {
        try {
            if (mSingleton == null) {
                return "error:the app is not ready";
            }
            return "ok:" + TexturePackInstaller.install(mSingleton, new File(folder),
                    android.net.Uri.parse(uri));
        } catch (Exception e) {
            android.util.Log.w("gwgrecomp", "texture pack not added", e);
            String why = e.getMessage();
            return "error:" + (why != null ? why : e.toString());
        }
    }

    /**
     * Called by the launcher with a save the player picked (Gameplay > Save backups): copies it
     * into folder, where the launcher checks it. Answers "ok:NAME" or "error:WHY".
     */
    public static String saveCopy(String folder, String uri) {
        try {
            if (mSingleton == null) {
                return "error:the app is not ready";
            }
            File copy = new File(folder, "picked.tmp");
            // The game's save is 5568 bytes.
            SongInstaller.copy(mSingleton, android.net.Uri.parse(uri), copy, 1 << 20);
            return "ok:" + copy.getName();
        } catch (Exception e) {
            android.util.Log.w("gwgrecomp", "save not copied", e);
            String why = e.getMessage();
            return "error:" + (why != null ? why : e.toString());
        }
    }

    /** Called by the runner once the game has closed: "Restart the game" in the menu. */
    public static void restartGame() {
        if (mSingleton != null) {
            RelaunchActivity.restart(mSingleton);
        }
    }

    /**
     * Asks the phone to show this many pictures a second (0: as many as it can), at the size it
     * uses now. Says how many it will.
     */
    @SuppressWarnings("deprecation")  // getDefaultDisplay: for Android before 11
    public static float askForRate(float wanted) {
        if (mSingleton == null) {
            return 60;
        }
        android.view.Display display = mSingleton.getWindowManager().getDefaultDisplay();
        android.view.Display.Mode now = display.getMode();
        android.view.Display.Mode best = now;
        for (android.view.Display.Mode mode : display.getSupportedModes()) {
            if (mode.getPhysicalWidth() != now.getPhysicalWidth()
                    || mode.getPhysicalHeight() != now.getPhysicalHeight()) {
                continue;
            }
            float rate = mode.getRefreshRate();
            float so_far = best.getRefreshRate();
            // Enough for what is wanted and no more, or else the most there is.
            boolean enough = wanted > 0 && rate >= wanted - 1;
            boolean had_enough = wanted > 0 && so_far >= wanted - 1;
            if (enough ? !had_enough || rate < so_far : !had_enough && rate > so_far) {
                best = mode;
            }
        }
        final int id = best.getModeId();
        mSingleton.runOnUiThread(() -> {
            android.view.WindowManager.LayoutParams attributes =
                    mSingleton.getWindow().getAttributes();
            attributes.preferredDisplayModeId = id;
            mSingleton.getWindow().setAttributes(attributes);
        });
        return best.getRefreshRate();
    }

    /** SDL is linked into libmain.so, so that is the only library to load. */
    @Override
    protected String[] getLibraries() {
        return new String[] {"main"};
    }

    /** The runner's command line (COMMAND_LINE.md): where everything is. */
    @Override
    protected String[] getArguments() {
        File files = getFilesDir();
        String libs = getApplicationInfo().nativeLibraryDir;
        // Restarted from the in-game menu: straight to the game.
        boolean play = getIntent() != null
                && getIntent().getBooleanExtra(RelaunchActivity.EXTRA_PLAY, false);
        String[] arguments = {
            "--sys-dir", new File(files, "Sys").getPath(),
            "--game", new File(files, "game/RGLE7D").getPath(),
            "--module", new File(libs, "libgRGLE7D_recomp.so").getPath(),
            "--user-dir", new File(files, "user").getPath(),
            "--fullscreen",
            "--launcher",
        };
        return play ? java.util.Arrays.copyOf(arguments, arguments.length - 1) : arguments;
    }

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        // SDL's layout holds the game's surface; the touch controls go over it.
        if (mLayout != null && !mBrokenLibraries) {
            touchControls = new TouchControlsView(this);
            mLayout.addView(touchControls, new ViewGroup.LayoutParams(
                    ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT));
            applyTouchSettings();
            // The launcher before the game may have changed them.
            touchControls.setOnGameStarted(this::applyTouchSettings);
            touchControls.setOnMenuRequest(request -> {
                if (request == 1) {
                    showTouchSettings();
                } else {
                    showChat();
                }
            });
            InputManager inputManager = (InputManager) getSystemService(Context.INPUT_SERVICE);
            if (inputManager != null) {
                inputManager.registerInputDeviceListener(this, null);
            }
            touchControls.setGamepadConnected(anyGamepadConnected());
        }
    }

    @Override
    protected void onDestroy() {
        InputManager inputManager = (InputManager) getSystemService(Context.INPUT_SERVICE);
        if (inputManager != null && touchControls != null) {
            inputManager.unregisterInputDeviceListener(this);
        }
        super.onDestroy();
    }

    // Touch controls settings: when they show (0 Auto: not while a gamepad is connected, 1 Always,
    // 2 Off), their size (descore's nine steps) and opacity. They are in config.ini with the other
    // settings (the launcher's Controls page has them too).

    private String userDirectory() {
        return new File(getFilesDir(), "user").getPath();
    }

    private int[] touchSettings() {
        int[] values = TouchControlsView.nativeTouchSettings(userDirectory());
        return values != null && values.length == 3 ? values : new int[] {0, 2, 30};
    }

    private void applyTouchSettings() {
        if (touchControls != null) {
            int[] values = touchSettings();
            touchControls.setSettings(values[0], values[1], values[2]);
        }
    }

    private void showTouchSettings() {
        int[] current = touchSettings();
        int pad = Math.round(16 * getResources().getDisplayMetrics().density);
        LinearLayout layout = new LinearLayout(this);
        layout.setOrientation(LinearLayout.VERTICAL);
        layout.setPadding(pad, pad, pad, 0);

        RadioGroup mode = new RadioGroup(this);
        String[] modes = {"Auto (hidden while a gamepad is used)", "Always", "Off"};
        for (int i = 0; i < modes.length; i++) {
            RadioButton button = new RadioButton(this);
            button.setId(View.generateViewId());
            button.setText(modes[i]);
            button.setTag(i);
            mode.addView(button);
            if (current[0] == i) {
                mode.check(button.getId());
            }
        }
        layout.addView(mode);

        TextView sizeLabel = new TextView(this);
        SeekBar size = new SeekBar(this);
        size.setMax(8);
        size.setProgress(current[1]);
        TextView opacityLabel = new TextView(this);
        SeekBar opacity = new SeekBar(this);
        opacity.setMax(100);
        opacity.setProgress(current[2]);
        Runnable labels = () -> {
            sizeLabel.setText("Size: " + (size.getProgress() + 1) + " of 9");
            opacityLabel.setText("Opacity: " + opacity.getProgress() + "%");
        };
        labels.run();
        layout.addView(sizeLabel);
        layout.addView(size);
        layout.addView(opacityLabel);
        layout.addView(opacity);

        Runnable save = () -> {
            View checked = mode.findViewById(mode.getCheckedRadioButtonId());
            TouchControlsView.nativeSaveTouchSettings(userDirectory(),
                    checked != null ? (int) checked.getTag() : 0, size.getProgress(),
                    opacity.getProgress());
            labels.run();
            applyTouchSettings();
        };
        mode.setOnCheckedChangeListener((group, id) -> save.run());
        SeekBar.OnSeekBarChangeListener changed = new SeekBar.OnSeekBarChangeListener() {
            @Override
            public void onProgressChanged(SeekBar bar, int value, boolean fromUser) {
                save.run();
            }

            @Override
            public void onStartTrackingTouch(SeekBar bar) {
            }

            @Override
            public void onStopTrackingTouch(SeekBar bar) {
            }
        };
        size.setOnSeekBarChangeListener(changed);
        opacity.setOnSeekBarChangeListener(changed);

        new AlertDialog.Builder(this, android.R.style.Theme_DeviceDefault_Dialog_Alert)
                .setTitle("Touch controls")
                .setView(layout)
                .setPositiveButton("Done", null)
                .show();
    }

    // A line to send to the other players: shown over the game with theirs. Plain Latin letters,
    // digits and punctuation only (the rest is left out), 255 characters at most.
    private void showChat() {
        EditText input = new EditText(this);
        input.setSingleLine(true);
        input.setHint("Say something (/help for commands)");
        input.setFilters(new InputFilter[] {new InputFilter.LengthFilter(255)});
        input.setImeOptions(EditorInfo.IME_ACTION_SEND);
        AlertDialog dialog = new AlertDialog.Builder(this,
                android.R.style.Theme_DeviceDefault_Dialog_Alert)
                .setTitle("Chat")
                .setView(input)
                .setPositiveButton("Send", (d, which) -> sendChat(input.getText().toString()))
                .setNegativeButton("Cancel", null)
                .create();
        input.setOnEditorActionListener((view, action, event) -> {
            if (action == EditorInfo.IME_ACTION_SEND) {
                sendChat(input.getText().toString());
                dialog.dismiss();
                return true;
            }
            return false;
        });
        dialog.show();
        input.requestFocus();
    }

    private void sendChat(String text) {
        String problem = TouchControlsView.nativeSendChat(text);
        if (problem != null && !problem.isEmpty()) {
            Toast.makeText(this, problem, Toast.LENGTH_LONG).show();
        }
    }

    // In the game, Back opens the in-game menu (or goes back in it) instead of closing the app (SDL's
    // default), which on a phone is one press away in the middle of a game; the menu has
    // Quit. In the launcher it goes to SDL: a page back there, or quit.
    // Not a gamepad's own Back (some controllers send B as one): SDL hands that to the game.
    @Override
    public boolean dispatchKeyEvent(KeyEvent event) {
        if (event.getKeyCode() == KeyEvent.KEYCODE_BACK && !isGamepadEvent(event.getSource())
                && touchControls != null && touchControls.isGameActive()) {
            if (event.getAction() == KeyEvent.ACTION_UP) {
                if (!touchControls.menuBack()) {
                    showTouchSettings();
                }
            }
            return true;
        }
        if (touchControls != null && event.getAction() == KeyEvent.ACTION_DOWN
                && isGamepadEvent(event.getSource())) {
            touchControls.gamepadUsed();
        }
        return super.dispatchKeyEvent(event);
    }

    // A stick, trigger or D-pad pushed well past what sticks report at rest.
    @Override
    public boolean dispatchGenericMotionEvent(MotionEvent event) {
        if (touchControls != null && isGamepadEvent(event.getSource())) {
            for (int axis : GAMEPAD_AXES) {
                if (Math.abs(event.getAxisValue(axis)) > 0.5f) {
                    touchControls.gamepadUsed();
                    break;
                }
            }
        }
        return super.dispatchGenericMotionEvent(event);
    }

    private static final int[] GAMEPAD_AXES = {MotionEvent.AXIS_X, MotionEvent.AXIS_Y,
            MotionEvent.AXIS_Z, MotionEvent.AXIS_RZ, MotionEvent.AXIS_HAT_X,
            MotionEvent.AXIS_HAT_Y, MotionEvent.AXIS_LTRIGGER, MotionEvent.AXIS_RTRIGGER,
            MotionEvent.AXIS_GAS, MotionEvent.AXIS_BRAKE};

    // On Auto the controls hide while a gamepad is connected, a handheld's built-in one included.
    @Override
    public void onInputDeviceAdded(int deviceId) {
        if (touchControls != null) {
            touchControls.setGamepadConnected(anyGamepadConnected());
        }
    }

    @Override
    public void onInputDeviceRemoved(int deviceId) {
        if (touchControls != null) {
            touchControls.setGamepadConnected(anyGamepadConnected());
        }
    }

    @Override
    public void onInputDeviceChanged(int deviceId) {
    }

    private static boolean isGamepadEvent(int source) {
        return (source & InputDevice.SOURCE_GAMEPAD) == InputDevice.SOURCE_GAMEPAD
                || (source & InputDevice.SOURCE_JOYSTICK) == InputDevice.SOURCE_JOYSTICK;
    }

    private static boolean anyGamepadConnected() {
        for (int id : InputDevice.getDeviceIds()) {
            InputDevice device = InputDevice.getDevice(id);
            if (device != null && !device.isVirtual() && isGamepadEvent(device.getSources())) {
                return true;
            }
        }
        return false;
    }

    // SDL hides the system bars once, when the game's window goes fullscreen. Hide them again
    // whenever the window gets focus back (after the settings dialog, say).
    @Override
    public void onWindowFocusChanged(boolean hasFocus) {
        super.onWindowFocusChanged(hasFocus);
        if (hasFocus) {
            int flags = View.SYSTEM_UI_FLAG_FULLSCREEN
                    | View.SYSTEM_UI_FLAG_HIDE_NAVIGATION
                    | View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
                    | View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
                    | View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
                    | View.SYSTEM_UI_FLAG_LAYOUT_STABLE;
            getWindow().getDecorView().setSystemUiVisibility(flags);
            // The window takes the system UI flags of all its views together: the overlay's too.
            if (touchControls != null) {
                touchControls.setSystemUiVisibility(flags);
            }
        }
    }
}
