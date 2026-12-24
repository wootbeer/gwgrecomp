package io.github.wootbeer.gwgrecomp;

import android.content.Context;
import android.net.Uri;

import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.util.Locale;
import java.util.zip.ZipEntry;
import java.util.zip.ZipInputStream;

/** Unpacks a texture pack zip the player picked into the Textures folder. */
final class TexturePackInstaller {
    /** A zip can hold far more than its size: stop at what no real pack needs. */
    private static final long MAX_BYTES = 4L * 1024 * 1024 * 1024;
    private static final int MAX_FILES = 50000;

    private TexturePackInstaller() {
    }

    /** What was added; IOException says why not. */
    static String install(Context context, File textures, Uri uri) throws IOException {
        String name = GpuDriverInstaller.displayName(context, uri).replaceAll("(?i)\\.zip$", "")
                .replaceAll("[^A-Za-z0-9._ -]+", "_").replaceAll("^[._ ]+", "");
        if (name.isEmpty()) {
            name = "pack";
        }
        name = name.substring(0, Math.min(name.length(), 60)).trim();
        File staging = new File(textures, ".adding");
        GpuDriverInstaller.deleteTree(staging);
        if (!staging.mkdirs()) {
            throw new IOException("can't make " + staging);
        }
        try {
            int count = unzip(context, uri, staging);
            if (count == 0) {
                throw new IOException("no textures in it (a zip with tex1_... PNG or DDS files)");
            }
            File folder = new File(textures, name);
            GpuDriverInstaller.deleteTree(folder);
            if (!staging.renameTo(folder)) {
                throw new IOException("can't save it");
            }
            return name + " (" + count + " textures)";
        } finally {
            GpuDriverInstaller.deleteTree(staging);
        }
    }

    /** The textures only, without the zip's folders: their names are all the game goes by. */
    private static int unzip(Context context, Uri uri, File folder) throws IOException {
        int count = 0;
        long total = 0;
        byte[] buffer = new byte[65536];
        InputStream picked = context.getContentResolver().openInputStream(uri);
        if (picked == null) {
            throw new IOException("can't open it");
        }
        try (ZipInputStream in = new ZipInputStream(picked)) {
            ZipEntry entry;
            while ((entry = in.getNextEntry()) != null) {
                String base = entry.getName().replace('\\', '/');
                base = base.substring(base.lastIndexOf('/') + 1);
                if (entry.isDirectory()
                        || !base.toLowerCase(Locale.ROOT).matches("tex1_[a-z0-9_$]+\\.(png|dds)")) {
                    continue;
                }
                if (++count > MAX_FILES) {
                    throw new IOException("too many files in it");
                }
                try (OutputStream out = new FileOutputStream(new File(folder, base))) {
                    int n;
                    while ((n = in.read(buffer)) > 0) {
                        total += n;
                        if (total > MAX_BYTES) {
                            throw new IOException("it is too big");
                        }
                        out.write(buffer, 0, n);
                    }
                }
            }
        }
        return count;
    }
}
