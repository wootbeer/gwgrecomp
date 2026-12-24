package io.github.wootbeer.gwgrecomp;

import android.content.ClipData;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.content.pm.PackageInfo;
import android.net.Uri;
import android.os.Build;
import android.util.Log;

import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.OutputStream;
import java.io.RandomAccessFile;
import java.nio.charset.StandardCharsets;
import java.text.SimpleDateFormat;
import java.util.Date;
import java.util.Locale;
import java.util.regex.Pattern;

/**
 * The game's logs, for players to send with a bug report: in the user folder, log.txt (the
 * latest run), log-previous.txt and crash_log.txt, which the runner's crash handler writes
 * (ModernGekko's tools/crash_report.cpp). From ortarecomp's Android build, by the same author.
 */
final class LogFiles {
    private static final String TAG = "gwgrecomp";
    private static final String CRASH_LOG = "crash_log.txt";
    private static final String SEEN_CRASH = "seen_crash";

    /** Only so much of each log goes in the shared file: its end, where the trouble is. */
    private static final int MAX_LOG_BYTES = 1024 * 1024;
    /** Online runs print players' addresses. */
    private static final Pattern ADDRESS = Pattern.compile("\\b\\d{1,3}(\\.\\d{1,3}){3}\\b");

    private LogFiles() {
    }

    private static File folder(Context context) {
        return new File(context.getFilesDir(), "user");
    }

    /** Whether the game crashed since this was last asked. */
    static boolean newCrash(Context context) {
        long written = new File(folder(context), CRASH_LOG).lastModified();
        SharedPreferences prefs = context.getSharedPreferences("logs", Context.MODE_PRIVATE);
        if (written == 0 || written == prefs.getLong(SEEN_CRASH, 0)) {
            return false;
        }
        prefs.edit().putLong(SEEN_CRASH, written).apply();
        return true;
    }

    /** A share sheet for one text file with the device, the app's version and both runs' logs. */
    static Intent shareIntent(Context context) {
        File file;
        try {
            file = writeReport(context);
        } catch (IOException e) {
            Log.e(TAG, "Couldn't write the log for sharing", e);
            return null;
        }
        Uri uri = LogProvider.uriFor(context, file);
        Intent send = new Intent(Intent.ACTION_SEND);
        send.setType("text/plain");
        send.putExtra(Intent.EXTRA_STREAM, uri);
        send.putExtra(Intent.EXTRA_SUBJECT, "Geometry Wars: Galaxies Recompiled log");
        // Some share targets read the file through the clip data, so it carries the grant too.
        send.setClipData(ClipData.newRawUri(file.getName(), uri));
        send.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
        Intent chooser = Intent.createChooser(send, "Share the game's log");
        chooser.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
        return chooser;
    }

    private static File writeReport(Context context) throws IOException {
        File folder = LogProvider.folder(context);
        if (!folder.isDirectory() && !folder.mkdirs()) {
            throw new IOException("Couldn't create " + folder);
        }
        File report = new File(folder, "gwgrecomp-log.txt");
        File dir = folder(context);
        try (OutputStream out = new FileOutputStream(report)) {
            write(out, header(context));
            section(out, "Latest crash", new File(dir, CRASH_LOG));
            section(out, "Log, latest run", new File(dir, "log.txt"));
            section(out, "Log, run before", new File(dir, "log-previous.txt"));
        }
        return report;
    }

    private static String header(Context context) {
        String version = "unknown";
        try {
            PackageInfo info = context.getPackageManager().getPackageInfo(context.getPackageName(), 0);
            version = info.versionName + " (" + info.getLongVersionCode() + ")";
        } catch (Exception e) {
            // Leave it unknown.
        }
        StringBuilder text = new StringBuilder();
        text.append("Geometry Wars: Galaxies Recompiled ").append(version).append('\n');
        text.append("Device: ").append(Build.MANUFACTURER).append(' ').append(Build.MODEL)
                .append(" (").append(Build.DEVICE).append(")\n");
        if (Build.VERSION.SDK_INT >= 31) {
            text.append("SoC: ").append(Build.SOC_MANUFACTURER).append(' ').append(Build.SOC_MODEL).append('\n');
        }
        text.append("Android ").append(Build.VERSION.RELEASE).append(" (API ").append(Build.VERSION.SDK_INT).append(")\n");
        text.append("Shared: ").append(timestamp(System.currentTimeMillis())).append('\n');
        return text.toString();
    }

    private static void section(OutputStream out, String title, File file) throws IOException {
        if (!file.exists()) {
            write(out, "\n===== " + title + ": none =====\n");
            return;
        }
        write(out, "\n===== " + title + " (written " + timestamp(file.lastModified()) + ") =====\n");
        try (RandomAccessFile in = new RandomAccessFile(file, "r")) {
            long length = in.length();
            if (length > MAX_LOG_BYTES) {
                write(out, "[... the first " + (length - MAX_LOG_BYTES) + " bytes left out ...]\n");
                in.seek(length - MAX_LOG_BYTES);
            }
            byte[] tail = new byte[(int) Math.min(length, MAX_LOG_BYTES)];
            in.readFully(tail);
            write(out, ADDRESS.matcher(new String(tail, StandardCharsets.UTF_8)).replaceAll("(address)"));
        }
    }

    private static String timestamp(long millis) {
        return new SimpleDateFormat("yyyy-MM-dd HH:mm:ss", Locale.ROOT).format(new Date(millis));
    }

    private static void write(OutputStream out, String text) throws IOException {
        out.write(text.getBytes(StandardCharsets.UTF_8));
    }
}
