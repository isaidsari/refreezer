package r.r.refreezer;

import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;

/**
 * File checks and writes used when saving downloads.
 * Pure Java (no Android dependencies) so it can be unit tested on the JVM.
 */
public final class SaveFiles {

    private SaveFiles() {
    }

    //Complete JPEG: starts with SOI and ends with EOI (some encoders add padding after it)
    static boolean isJpeg(File file) {
        if (file.length() < 128) return false;
        try (java.io.RandomAccessFile raf = new java.io.RandomAccessFile(file, "r")) {
            if (raf.read() != 0xFF || raf.read() != 0xD8) return false;
            long tail = Math.min(file.length(), 1024);
            byte[] end = new byte[(int) tail];
            raf.seek(file.length() - tail);
            raf.readFully(end);
            for (int i = end.length - 2; i >= 0; i--) {
                if ((end[i] & 0xFF) == 0xFF && (end[i + 1] & 0xFF) == 0xD9) return true;
            }
            return false;
        } catch (Exception e) {
            return false;
        }
    }

    //Checks the decrypted file is the audio format its name says (FLAC / MP3)
    static boolean isValidAudio(File file, String name) {
        if (file.length() < 1024) return false;
        try (java.io.RandomAccessFile raf = new java.io.RandomAccessFile(file, "r")) {
            byte[] h = new byte[10];
            raf.readFully(h);
            long offset = 0;
            //Skip leading ID3v2 tag
            if (h[0] == 'I' && h[1] == 'D' && h[2] == '3') {
                offset = 10 + Id3v24Writer.syncsafe(h, 6) + ((h[5] & 0x10) != 0 ? 10 : 0);
                if (offset + 4 > file.length()) return false;
                raf.seek(offset);
                raf.readFully(h, 0, 4);
            }
            if (name.toLowerCase().endsWith(".flac"))
                return h[0] == 'f' && h[1] == 'L' && h[2] == 'a' && h[3] == 'C';
            //MP3: two consecutive MPEG layer III frame headers near the start (garbage rarely has that)
            byte[] data = new byte[(int) Math.min(file.length() - offset, 32 * 1024)];
            raf.seek(offset);
            raf.readFully(data);
            return findMp3Frames(data);
        } catch (Exception e) {
            return false;
        }
    }

    static boolean findMp3Frames(byte[] data) {
        for (int i = 0; i + 4 <= data.length; i++) {
            int length = mp3FrameLength(data, i);
            if (length <= 0) continue;
            if (i + length + 4 > data.length) return false;
            if (mp3FrameLength(data, i + length) > 0) return true;
        }
        return false;
    }

    //Length of the MPEG audio layer III frame starting at offset, -1 if no valid header there
    static int mp3FrameLength(byte[] d, int o) {
        int b1 = d[o] & 0xFF, b2 = d[o + 1] & 0xFF, b3 = d[o + 2] & 0xFF;
        if (b1 != 0xFF || (b2 & 0xE0) != 0xE0) return -1;
        int version = (b2 >> 3) & 0x03; //3 = MPEG1, 2 = MPEG2, 0 = MPEG2.5
        int layer = (b2 >> 1) & 0x03; //1 = layer III
        if (version == 1 || layer != 1) return -1;
        int bitrateIndex = (b3 >> 4) & 0x0F;
        int sampleIndex = (b3 >> 2) & 0x03;
        if (bitrateIndex == 0 || bitrateIndex == 15 || sampleIndex == 3) return -1;
        int padding = (b3 >> 1) & 0x01;
        int[] bitratesV1 = {0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320};
        int[] bitratesV2 = {0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160};
        int[] rates = {44100, 48000, 32000};
        int sampleRate = rates[sampleIndex] / (version == 3 ? 1 : (version == 2 ? 2 : 4));
        int bitrate = (version == 3 ? bitratesV1 : bitratesV2)[bitrateIndex] * 1000;
        return (version == 3 ? 144 : 72) * bitrate / sampleRate + padding;
    }

    //Writes through a hidden temporary file and renames, never leaves a half written file
    static void writeAtomically(File target, byte[] data) throws IOException {
        File tmp = new File(target.getParentFile(), "." + target.getName() + ".tmp");
        try {
            try (FileOutputStream out = new FileOutputStream(tmp)) {
                out.write(data);
                out.getFD().sync();
            }
            if (!tmp.renameTo(target)) {
                if (!(target.delete() && tmp.renameTo(target)))
                    throw new IOException("Unable to write " + target.getPath());
            }
        } finally {
            tmp.delete();
        }
    }

    //Returns once the file's data is really on the storage
    static void sync(File file) throws IOException {
        try (java.io.RandomAccessFile raf = new java.io.RandomAccessFile(file, "rw")) {
            raf.getFD().sync();
        }
    }

    static byte[] readAll(File file) throws IOException {
        try (java.io.RandomAccessFile raf = new java.io.RandomAccessFile(file, "r")) {
            byte[] data = new byte[(int) raf.length()];
            raf.readFully(data);
            return data;
        }
    }


    //.lrc files have no declared encoding, players guess it. A UTF-8 BOM makes them read
    //Turkish and other non-Latin text correctly instead of guessing Latin-1/Windows-1254
    static byte[] lrcBytes(String lrc) {
        byte[] text = lrc.getBytes(java.nio.charset.StandardCharsets.UTF_8);
        byte[] out = new byte[text.length + 3];
        out[0] = (byte) 0xEF;
        out[1] = (byte) 0xBB;
        out[2] = (byte) 0xBF;
        System.arraycopy(text, 0, out, 3, text.length);
        return out;
    }
}
