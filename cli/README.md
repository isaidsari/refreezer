# refreezer-cli (proof of concept)

Runs the app's own Deezer login, stream URL, decrypt, file naming and tagging code
(`Deezer.java`, `DeezerDecryptor.java`, `Id3v24Writer.java`, `models/`) on a plain JVM,
without Android or Flutter. Those files are copied unchanged from `../android` at build time;
`src/main/java` only holds small stand-ins for `android.util.Log`, `android.util.Pair`,
`DownloadLog` and the settings classes of `DownloadService`.

```
gradle test                     # offline: decrypt round trip, MP3/FLAC tagging (needs ffmpeg), file naming
gradle installDist
export REFREEZER_ARL=...        # or --arl-file FILE (chmod 600)
build/install/refreezer-cli/bin/refreezer-cli download <trackId> --out ~/Music --quality flac
build/install/refreezer-cli/bin/refreezer-cli tag song.flac track.json album.json [cover.jpg]
```

One track at a time, no resume, no queue or database. The `download` command has not been
run against Deezer yet.
