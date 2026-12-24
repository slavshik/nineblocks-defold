# Nine Blocks

A 9×9 block puzzle made with [Defold](https://defold.com). Drag shapes onto the board and fill rows, columns or 3×3 squares to clear them. Three power-ups help when space runs out: a single dot, a bomb and a shuffle.

Runs on the web, macOS and iOS.

## Getting started

You need macOS with Defold 1.14.2 installed in `/Applications`. The build script downloads the matching `bob.jar` on first use.

```sh
./build.sh run      # build and launch the macOS app (debug)
./build.sh html5    # bundle for the web
./build.sh serve    # serve the web bundle on port 8000
./build.sh ios      # signed iOS app; needs a .mobileprovision in the project root
```

You can also open `game.project` in the Defold editor.

## Development

```sh
./build.sh build    # compile only
./build.sh lint     # luacheck (brew install luacheck)
./build.sh assets   # regenerate assets/ from source/ (needs node, ffmpeg, ImageMagick)
```

- `main/`: game code, with the game logic in `main/game/`
- `source/`: original art, audio, fonts and 3D models
- `assets/`: generated from `source/`; don't edit by hand

See [AGENTS.md](AGENTS.md) for the full layout, conventions and known issues.

## Credits

Set in [Nunito](https://fonts.google.com/specimen/Nunito), licensed under the SIL Open Font License.
