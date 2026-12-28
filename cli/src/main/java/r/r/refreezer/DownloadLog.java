package r.r.refreezer;

/** CLI logger with the methods Deezer.java uses, prints to stderr. */
public class DownloadLog {
    boolean verbose = true;

    void error(String info) { System.err.println("E: " + info); }

    void warn(String info) { if (verbose) System.err.println("W: " + info); }
}
