package juno.host;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.time.Instant;
import java.time.format.DateTimeFormatter;
import java.time.temporal.ChronoUnit;
import java.util.HexFormat;

/**
 * The small Java facade for session facts and content hashing. Like HostFiles it is static
 * and narrow, so Juno keeps its host boundary explicit.
 */
public final class HostRuntime {
    private HostRuntime() {
    }

    /** True when Juno has an attached terminal that can answer a prompt. */
    public static boolean interactive() {
        return System.console() != null;
    }

    /** The SHA-256 of the UTF-8 text as lowercase hex. */
    public static String sha256(String text) {
        try {
            MessageDigest digest = MessageDigest.getInstance("SHA-256");
            return HexFormat.of().formatHex(digest.digest(text.getBytes(StandardCharsets.UTF_8)));
        } catch (NoSuchAlgorithmException cause) {
            throw new IllegalStateException("SHA-256 is unavailable", cause);
        }
    }

    /** The time in UTC as ISO-8601 text with second precision, such as 2026-12-15T13:52:21Z. */
    public static String formatTime(long millis) {
        Instant at = Instant.ofEpochMilli(millis).truncatedTo(ChronoUnit.SECONDS);
        return DateTimeFormatter.ISO_INSTANT.format(at);
    }
}
