#!/bin/bash
# Downloads a made-up album with the app's own download code and times it.
#   ./run.sh <git ref, or "." for the files as they are> [key=value ...]
set -e
HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="$(git -C "$HERE" rev-parse --show-toplevel)"
WORK="${BENCH_WORK:-/tmp/download-bench-build}"
LIBS="${BENCH_LIBS:-$WORK/libs}"
JAVA_DIR=android/app/src/main/java/r/r/refreezer
REF="$1"; shift
NAME="$(echo "$REF" | tr '/.' '__')"
OUT="$WORK/$NAME"
mkdir -p "$OUT" "$LIBS"
get() { [ -f "$LIBS/$(basename "$1")" ] || curl -sSf -o "$LIBS/$(basename "$1")" "https://repo.maven.apache.org/maven2/$1"; }
get com/squareup/okhttp/okhttp/2.7.5/okhttp-2.7.5.jar
get com/squareup/okhttp/okhttp-urlconnection/2.7.5/okhttp-urlconnection-2.7.5.jar
get com/squareup/okio/okio/1.6.0/okio-1.6.0.jar
[ -n "$BENCH_TAGGER" ] || get net/jthink/jaudiotagger/2.2.5/jaudiotagger-2.2.5.jar
[ -f "$WORK/bench.p12" ] || keytool -genkeypair -alias bench -keyalg EC -groupname secp256r1 -storetype PKCS12 -keystore "$WORK/bench.p12" \
  -storepass benchpass -dname CN=bench -validity 3650 \
  -ext san=dns:api.deezer.com,dns:www.deezer.com,dns:auth.deezer.com,dns:pipe.deezer.com,dns:media.deezer.com,dns:cdnt-stream.dzcdn.net,dns:e-cdn-images.deezer.com,dns:cdn-images.dzcdn.net 2>/dev/null
if [ -z "$BENCH_NO_BUILD" ]; then
  rm -rf "$OUT/app" "$OUT/classes"; mkdir -p "$OUT/app" "$OUT/classes"
  if [ "$REF" = . ]; then cp -r "$REPO/$JAVA_DIR/." "$OUT/app/"
  else git -C "$REPO" archive "$REF" "$JAVA_DIR" | tar -x -C "$OUT/app" --strip-components=8; fi
  # Screens and playback need the real Android
  rm -f "$OUT"/app/{MainActivity,StreamServer,SystemChannel,ChangeIconPlugin}.java
  javac -nowarn -encoding UTF-8 -d "$OUT/classes" -cp "$LIBS/*" $(find "$HERE/android" "$OUT/app" $BENCH_TAGGER "$HERE/src" -name '*.java') 2>&1 | grep -v '^Note:\|^Picked up' || true
fi
cd "$WORK"
exec java -Xmx3g --add-opens java.base/sun.security.ssl=ALL-UNNAMED -cp "$OUT/classes:$LIBS/*" r.r.refreezer.Bench \
  name="$REF" keystore="$WORK/bench.p12" dir="$WORK/data-$NAME" "$@" 2> "$OUT/stderr.log"
