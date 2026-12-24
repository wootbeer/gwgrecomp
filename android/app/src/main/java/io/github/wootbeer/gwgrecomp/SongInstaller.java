package io.github.wootbeer.gwgrecomp;

import android.content.Context;
import android.net.Uri;

import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.util.Locale;

/** Copies a song the player picked into the Music folder the game plays from. */
final class SongInstaller {
    private SongInstaller() {
    }

    /** The song's file name in folder; IOException says why it wasn't copied. */
    static String install(Context context, File folder, Uri uri) throws IOException {
        // The name comes from another app: no folders or control characters in it.
        String name = GpuDriverInstaller.displayName(context, uri)
                .replaceAll("[/\\\\:*?\"<>|\\p{Cntrl}]+", "_").replaceAll("^[._]+", "");
        if (name.length() > 100) {
            name = name.substring(name.length() - 100);
        }
        if (!name.toLowerCase(Locale.ROOT).matches(".+\\.(mp3|ogg|flac|wav)")) {
            throw new IOException("not an MP3, OGG, FLAC or WAV file (" + name + ")");
        }
        if (!folder.isDirectory() && !folder.mkdirs()) {
            throw new IOException("can't make " + folder);
        }
        File part = new File(folder, ".adding");
        copy(context, uri, part, Long.MAX_VALUE);
        if (!part.renameTo(new File(folder, name))) {
            //noinspection ResultOfMethodCallIgnored
            part.delete();
            throw new IOException("can't save it");
        }
        return name;
    }

    /** Copies uri to part, or leaves nothing there and throws. */
    static void copy(Context context, Uri uri, File part, long most) throws IOException {
        try (InputStream in = context.getContentResolver().openInputStream(uri);
                OutputStream out = new FileOutputStream(part)) {
            if (in == null) {
                throw new IOException("can't open it");
            }
            byte[] buffer = new byte[65536];
            int n;
            while ((n = in.read(buffer)) > 0) {
                most -= n;
                if (most < 0) {
                    throw new IOException("it is too big");
                }
                out.write(buffer, 0, n);
            }
        } catch (IOException | RuntimeException e) {
            //noinspection ResultOfMethodCallIgnored
            part.delete();
            throw e;
        }
    }
}
