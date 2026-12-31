# Download benchmark

Runs the app's own download code (`DownloadService`, `Deezer`, tagging, saving) on a computer against a
made-up Deezer server and measures it. Works with any version of the code, so two of them can be compared:

    ./run.sh 24cbd1b          # a commit or branch
    ./run.sh .                # the files as they are now
    ./run.sh . mbit=100 rtt=30 tracks=12 threads=2 quality=flac
    ./run.sh . trouble=cut    # connections break in the middle
    ./run.sh . play=1         # how fast tracks start and jump while streaming

Needs a JDK (17 or newer). The first run downloads five small libraries from Maven Central.

What it is made of:
- `android/`: stand-ins for the few Android classes the service uses.
- `src/FakeDeezer.java`: answers like Deezer does, with invented albums and random audio. Each request takes
  20 to 120 ms on the server (`think=2` doubles that).
- `src/Link.java`: the internet connection. All bytes share one line of `mbit`, every round trip takes `rtt`
  ms, new connections start slowly like TCP does.
- HTTP goes through OkHttp 2.7.5, the code Android's own `HttpURLConnection` is built on, set up the same way.

`output` is a checksum over the names and contents of all saved files. Two versions that save the same
files print the same value.

`trouble` can be `cut`, `limit`, `session`, `jwt`, `nocover`, `album`, `lyrics`, `pause`, `gone`, `blip`, `login`,
`expired`, `clear` or `offline`, see `Bench.java` and `FakeDeezer.java`.

It says how versions compare, not how fast a phone will be: the real server, the real network, the phone's
storage and its processor are different.
