package juno.host;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardCopyOption;

/**
 * The host facts and file operations that Juno needs and the Zeron standard library does
 * not expose. This class is deliberately tiny and static: it is the only Java surface the
 * interpreter and executor touch, so the rest of Juno stays in Zeron.
 */
public final class HostFiles {
    private HostFiles() {
    }

    public static String name(String path) {
        Path fileName = Path.of(path).getFileName();
        return fileName == null ? "" : fileName.toString();
    }

    public static String fileExtension(String path) throws IOException {
        String name = name(path);
        int dot = name.lastIndexOf('.');
        if (dot < 0 || dot == name.length() - 1) {
            return "";
        }
        return name.substring(dot + 1);
    }

    public static long size(String path) throws IOException {
        return Files.size(Path.of(path));
    }

    public static long modified(String path) throws IOException {
        return Files.getLastModifiedTime(Path.of(path)).toMillis();
    }

    public static boolean isDirectory(String path) {
        return Files.isDirectory(Path.of(path));
    }

    public static void copy(String from, String to) throws IOException {
        Files.copy(Path.of(from), Path.of(to));
    }

    public static void move(String from, String to) throws IOException {
        Files.move(Path.of(from), Path.of(to));
    }

    public static void copyReplace(String from, String to) throws IOException {
        Files.copy(Path.of(from), Path.of(to), StandardCopyOption.REPLACE_EXISTING);
    }

    public static void moveReplace(String from, String to) throws IOException {
        Files.move(Path.of(from), Path.of(to), StandardCopyOption.REPLACE_EXISTING);
    }

    /**
     * Explains a host exception for the executor's report. Takes Object because Zeron's
     * facade overload check rejects an exception-typed argument; non-throwables fall back
     * to a generic message.
     */
    public static String describe(Object cause) {
        String message = cause instanceof Throwable throwable ? throwable.getMessage() : null;
        return message == null || message.isEmpty() ? "host I/O failure" : message;
    }
}
