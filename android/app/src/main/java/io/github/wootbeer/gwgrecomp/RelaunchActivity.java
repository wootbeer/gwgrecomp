package io.github.wootbeer.gwgrecomp;

import android.app.Activity;
import android.content.Intent;
import android.os.Bundle;
import android.os.Process;
import android.util.Log;

import java.io.File;

/**
 * "Restart the game" in the in-game menu: starts it again in a new process, as the emulated
 * console runs once per process. The game's process ends and this activity, in a process of its
 * own (":relaunch"), waits for it to be gone and then starts GameActivity, which goes straight
 * to the game (EXTRA_PLAY). From ortarecomp's.
 */
public class RelaunchActivity extends Activity {
    private static final String TAG = "gwgrecomp";
    static final String EXTRA_PLAY = "io.github.wootbeer.gwgrecomp.PLAY";
    static final String EXTRA_PID = "io.github.wootbeer.gwgrecomp.PID";

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        final int pid = getIntent().getIntExtra(EXTRA_PID, 0);
        new Thread(() -> {
            // At most 5 s: the game's process normally ends at once.
            File proc = new File("/proc/" + pid);
            for (int i = 0; i < 100 && pid > 0 && proc.exists(); i++) {
                try {
                    Thread.sleep(50);
                } catch (InterruptedException e) {
                    break;
                }
            }
            runOnUiThread(() -> {
                Intent game = new Intent(this, GameActivity.class);
                game.putExtra(EXTRA_PLAY, true);
                game.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_CLEAR_TASK);
                startActivity(game);
                finish();
                overridePendingTransition(0, 0);
                Process.killProcess(Process.myPid());
            });
        }, "relaunch").start();
    }

    /** Starts this activity and ends the game's process. Returns only if it could not. */
    static void restart(Activity from) {
        try {
            Intent intent = new Intent(from, RelaunchActivity.class);
            intent.putExtra(EXTRA_PID, Process.myPid());
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
            from.startActivity(intent);
        } catch (RuntimeException e) {
            Log.e(TAG, "Couldn't start the game again", e);
            return;
        }
        Process.killProcess(Process.myPid());
    }
}
