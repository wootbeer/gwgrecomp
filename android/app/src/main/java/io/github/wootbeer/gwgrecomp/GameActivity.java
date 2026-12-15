package io.github.wootbeer.gwgrecomp;

import java.io.File;

import org.libsdl.app.SDLActivity;

/**
 * The game: ModernGekko's runner (libmain.so, with Dolphin's core and SDL linked in) through
 * SDL's SDLActivity. SetupActivity has put the game, Dolphin's Sys data and our default
 * settings in the app's storage before this starts.
 */
public class GameActivity extends SDLActivity {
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
        return new String[] {
            "--sys-dir", new File(files, "Sys").getPath(),
            "--game", new File(files, "game/RGLE7D").getPath(),
            "--module", new File(libs, "libgRGLE7D_recomp.so").getPath(),
            "--user-dir", new File(files, "user").getPath(),
            "--fullscreen",
        };
    }
}
