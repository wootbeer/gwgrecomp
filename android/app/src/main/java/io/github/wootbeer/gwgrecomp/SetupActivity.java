package io.github.wootbeer.gwgrecomp;

import android.app.Activity;
import android.app.AlertDialog;
import android.content.Intent;
import android.content.res.AssetManager;
import android.net.Uri;
import android.os.Bundle;
import android.os.ParcelFileDescriptor;
import android.util.Log;
import android.view.Gravity;
import android.widget.Button;
import android.widget.LinearLayout;
import android.widget.TextView;

import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.security.MessageDigest;
import java.util.function.IntConsumer;

/**
 * First start: asks for the player's own disc image, extracts its game partition into the
 * app's storage (libmain.so's nativeExtractDisc, Dolphin's DiscIO) and checks main.dol; copies
 * Dolphin's Sys data and our default settings out of the APK. Then, and at every later start,
 * the game (GameActivity).
 */
public class SetupActivity extends Activity {
    private static final String TAG = "gwgrecomp";
    private static final int PICK_DISC = 1;
    /** SHA-1 of Geometry Wars: Galaxies (USA) RGLE7D's main.dol, as the Makefile checks it. */
    private static final String DOL_SHA1 = "a09042346f63a1569fe51b5a6da8b65e2c4f31db";

    static {
        System.loadLibrary("main");
    }

    private static native String nativeExtractDisc(String image, String folder, IntConsumer progress);

    private TextView text;
    private Button choose;
    private boolean sharing;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        if (LogFiles.newCrash(this)) {
            offerLogAfterCrash();
        } else {
            begin();
        }
    }

    /** Before the game starts again, so one that crashes at once can still be reported. */
    private void offerLogAfterCrash() {
        new AlertDialog.Builder(this, android.R.style.Theme_DeviceDefault_Dialog_Alert)
                .setTitle(R.string.crash_title)
                .setMessage(R.string.crash_text)
                .setPositiveButton(R.string.share_log, (dialog, which) -> {
                    Intent share = LogFiles.shareIntent(this);
                    if (share == null) {
                        begin();
                        return;
                    }
                    sharing = true;
                    startActivity(share);
                })
                .setNegativeButton(R.string.crash_not_now, (dialog, which) -> begin())
                .setOnCancelListener(dialog -> begin())
                .show();
    }

    /** Back from the share sheet: on to the game. */
    @Override
    protected void onResume() {
        super.onResume();
        if (sharing) {
            sharing = false;
            begin();
        }
    }

    private void begin() {
        if (gameReady() && assetsCurrent()) {
            startGame();
            return;
        }
        LinearLayout layout = new LinearLayout(this);
        layout.setOrientation(LinearLayout.VERTICAL);
        layout.setGravity(Gravity.CENTER);
        int pad = (int) (32 * getResources().getDisplayMetrics().density);
        layout.setPadding(pad, pad, pad, pad);
        text = new TextView(this);
        text.setTextSize(18);
        text.setGravity(Gravity.CENTER);
        layout.addView(text);
        choose = new Button(this);
        choose.setText(R.string.setup_choose);
        choose.setOnClickListener(v -> pickDisc());
        layout.addView(choose);
        setContentView(layout);

        if (gameReady()) {
            // Only the APK's assets are new (an update): copy them, then play.
            prepareInBackground(null);
        } else {
            text.setText(imported() ? R.string.setup_again : R.string.setup_text);
        }
    }

    private File gameDir() {
        return new File(getFilesDir(), "game/RGLE7D");
    }

    private boolean gameReady() {
        return imported() && new File(gameDir(), "files/GameAudioDataWii.spd").isFile();
    }

    /** True after any import, one by the first test versions too: those lost the files' names. */
    private boolean imported() {
        return new File(gameDir(), "sys/main.dol").isFile()
            && new File(getFilesDir(), "game/.verified").isFile();
    }

    /** The assets are copied again when the app's version changes. */
    private File assetsStamp() {
        return new File(getFilesDir(), "Sys/.version");
    }

    private String versionStamp() {
        try {
            return String.valueOf(getPackageManager().getPackageInfo(getPackageName(), 0).getLongVersionCode())
                + "-" + getPackageManager().getPackageInfo(getPackageName(), 0).lastUpdateTime;
        } catch (Exception e) {
            return "unknown";
        }
    }

    private boolean assetsCurrent() {
        try (FileInputStream in = new FileInputStream(assetsStamp())) {
            return new String(in.readAllBytes()).equals(versionStamp());
        } catch (IOException e) {
            return false;
        }
    }

    private void pickDisc() {
        Intent intent = new Intent(Intent.ACTION_OPEN_DOCUMENT);
        intent.addCategory(Intent.CATEGORY_OPENABLE);
        intent.setType("*/*");
        startActivityForResult(intent, PICK_DISC);
    }

    @Override
    protected void onActivityResult(int requestCode, int resultCode, Intent data) {
        super.onActivityResult(requestCode, resultCode, data);
        if (requestCode == PICK_DISC && resultCode == RESULT_OK && data != null && data.getData() != null) {
            prepareInBackground(data.getData());
        }
    }

    /** Extracts the disc (if one is given) and copies the assets, off the UI thread. */
    private void prepareInBackground(Uri disc) {
        choose.setEnabled(false);
        text.setText(R.string.setup_preparing);
        new Thread(() -> {
            String error = null;
            try {
                if (disc != null) {
                    error = extract(disc);
                }
                if (error == null) {
                    copyAssets();
                }
            } catch (Exception e) {
                Log.e(TAG, "setup failed", e);
                error = getString(R.string.setup_failed, String.valueOf(e.getMessage()));
            }
            final String message = error;
            runOnUiThread(() -> {
                if (message == null) {
                    startGame();
                } else {
                    text.setText(message);
                    choose.setEnabled(true);
                }
            });
        }).start();
    }

    private String extract(Uri disc) throws Exception {
        File game = gameDir();
        deleteRecursively(game.getParentFile());
        if (!game.mkdirs()) {
            throw new IOException("could not make " + game);
        }
        String result;
        // Dolphin reads the picked file through its descriptor: no copy of the image is made.
        try (ParcelFileDescriptor fd = getContentResolver().openFileDescriptor(disc, "r")) {
            if (fd == null) {
                throw new IOException("the picked file could not be opened");
            }
            result = nativeExtractDisc("/proc/self/fd/" + fd.getFd(), game.getPath(),
                percent -> runOnUiThread(() -> text.setText(getString(R.string.setup_extracting, percent))));
        }
        if (!result.isEmpty()) {
            deleteRecursively(game.getParentFile());
            return getString(R.string.setup_failed, result);
        }
        if (!DOL_SHA1.equals(sha1(new File(game, "sys/main.dol")))) {
            deleteRecursively(game.getParentFile());
            return getString(R.string.setup_wrong_disc);
        }
        new FileOutputStream(new File(getFilesDir(), "game/.verified")).close();
        return null;
    }

    /** Dolphin's Sys data and, unless the player has their own, our default settings. */
    private void copyAssets() throws IOException {
        File sys = new File(getFilesDir(), "Sys");
        deleteRecursively(sys);
        copyAssetTree(getAssets(), "Sys", sys, true);
        File user = new File(getFilesDir(), "user");
        copyAssetTree(getAssets(), "config", user, false);
        try (FileOutputStream out = new FileOutputStream(assetsStamp())) {
            out.write(versionStamp().getBytes());
        }
    }

    private static void copyAssetTree(AssetManager assets, String path, File target, boolean overwrite)
            throws IOException {
        String[] children = assets.list(path);
        if (children != null && children.length > 0) {
            target.mkdirs();
            for (String child : children) {
                copyAssetTree(assets, path + "/" + child, new File(target, child), overwrite);
            }
            return;
        }
        if (!overwrite && target.exists()) {
            return;
        }
        target.getParentFile().mkdirs();
        try (InputStream in = assets.open(path); OutputStream out = new FileOutputStream(target)) {
            in.transferTo(out);
        }
    }

    private static String sha1(File file) throws Exception {
        MessageDigest digest = MessageDigest.getInstance("SHA-1");
        try (InputStream in = new FileInputStream(file)) {
            byte[] buffer = new byte[1 << 16];
            int count;
            while ((count = in.read(buffer)) > 0) {
                digest.update(buffer, 0, count);
            }
        }
        StringBuilder hex = new StringBuilder();
        for (byte b : digest.digest()) {
            hex.append(String.format("%02x", b));
        }
        return hex.toString();
    }

    private static void deleteRecursively(File file) {
        File[] children = file.listFiles();
        if (children != null) {
            for (File child : children) {
                deleteRecursively(child);
            }
        }
        file.delete();
    }

    private void startGame() {
        startActivity(new Intent(this, GameActivity.class));
        finish();
    }
}
