# Galaxian on the web

The Mac game, running in a browser: both pictures, sound, saved high scores, and keys, mouse or controller. It is compiled to
WebAssembly and drawn with WebGL 2. The rules, screens, effects, input and sound are the Mac game's own source, copied from the
folder above (and from the BBCGameKit release it uses) at each build, with only the imports of Apple's frameworks changed.

## Building

```zsh
./build.sh      # puts the site in ~/Developer/Builds/Galaxian-Web/site (GALAXIAN_WEB_BUILD_DIR to change it)
./serve.sh      # plays it on this Mac at http://localhost:8123
```

It needs a Mac with Xcode, the [swift.org](https://www.swift.org/install/macos/) 6.4.4 toolchain installed for the current user, that
release's WebAssembly SDK (Xcode's own Swift can't build for the web), Node and Python. The first build downloads binaryen from npm,
to shrink the program.

To test it in a hidden, silent copy of Chrome, saving pictures as it goes:

```zsh
node tests/browser.mjs ~/Developer/Builds/Galaxian-Web/site <pictures folder>
```

## Putting it on a web server

Copy everything in `site`, including `.htaccess`. That file is for Apache: it allows WebAssembly to run and lets browsers keep the
files. Any other server that can send plain files will do, if its security policy allows `'wasm-unsafe-eval'`. The download is about
3 MB. The build gzips the program and artwork and the page unpacks them, so the server need not compress anything, and each build
marks its files with `?v=` and a code made from their contents, so browsers fetch new ones after a change.

## What is here

| Path | What |
|---|---|
| `sync.sh` | Copies the game's source into `Sources/Generated` (not kept in git) |
| `Sources/AppleShims` | Small stand-ins for the parts of Apple's frameworks the game uses |
| `Sources/GalaxianWeb` | Joins the game to the page |
| `page` | The page: WebGL drawing, keys, mouse, controllers, sound, saved settings |
| `Exporter` | A Mac tool that saves the artwork, drawn by the game's own code |

## Differences from the Mac

- The number keys `1` to `9`, `0`, `-` and `=` do the same as `F1` to `F12`, as browsers and Windows use some of those.
- The reverb is a close imitation of the Mac's.
- A controller has no battery warning, light bar colours or trigger resistance.
- `Int` is 32 bits on the web, so `sync.sh` stops if it finds a shift that needs 64.
