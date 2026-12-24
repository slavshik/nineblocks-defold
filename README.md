# Nine Blocks

A 9×9 block puzzle built with [Defold](https://defold.com) for web, macOS, and iOS. Drag shapes onto the board to clear rows, columns, and 3×3 squares, with dot, bomb, and shuffle power-ups.

**[Play the web demo](https://slavshik.github.io/nineblocks-defold/)**

## Usage

Open `game.project` in Defold 1.14.2, or use `build.sh` (requires Defold.app or JDK 21+; fetches `bob.jar` automatically):

```sh
./build.sh run      # build and launch macOS app (debug)
./build.sh html5    # bundle for web -> dist/html5
./build.sh serve    # serve web bundle on port 8000
./build.sh ios      # sign and install on iOS (needs *.mobileprovision)
./build.sh build    # compile check
./build.sh lint     # run luacheck
./build.sh assets   # rebuild assets/ from source/ (node, ffmpeg, magick)
```

See [AGENTS.md](AGENTS.md) for project layout, conventions, and known issues.

Font: [Nunito](https://fonts.google.com/specimen/Nunito) (OFL).
