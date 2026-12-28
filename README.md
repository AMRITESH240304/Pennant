# Pennant

Sticky notes for macOS that hang from the edge of your screen. Each note folds into a thin strip, and unrolls like a banner when you click it.

[![Pennant demo](docs/demo.gif)](docs/demo.mp4)


## What it does

- **Unrolls and folds** with a click on the title bar. Point at a folded strip to see its title.
- **Markdown as you type**: headings, bold, italics, lists, tick boxes, links, images and code. Click a piece to edit its source.
- **Equations** in LaTeX, such as `$E = mc^2$`.
- **Drawing** anywhere on a note. Press the pencil to start and `Esc` to go back to typing.
- **Eight colours and fifteen house banners**, from the palette button.
- **Left, right, both sides or top** of the screen. Drag a note to move it.
- Stays out of the way of fullscreen apps, and opens at login unless you turn that off.

## Install

You need macOS 14 or later, Apple's Command Line Tools with Swift 6 or later (`xcode-select --install`), and an internet connection for the first build.

```sh
./build.sh
```

This runs the tests, builds the app, puts it in `/Applications` and opens it. Run it again to update; your notes are kept.

## Use

- **New note**: click the Pennant logo in the menu bar, then New Note.
- **Choose the edge**: the same menu, under Stick Notes To.
- **Add your own banner**: put a PNG of about 460 × 811 pixels in `~/Library/Application Support/Pennant/Houses` and restart Pennant.
- **Settings**: click Pennant in the Dock, then press `⌘,`.
- **Delete a note**: right-click its title bar, then Delete Note.

Notes are saved on your Mac in `~/Library/Application Support/Pennant/notes.json`.

## Develop

```sh
swift test
```

The code is in `Sources/Pennant`, split into models, view models, views and services. Sizes, colours and timings are in `Constants/`.

Equations are drawn with [SwiftMath](https://github.com/mgriebling/SwiftMath).

## License

The code is under the [MIT license](LICENSE).

The banner pictures in `Houses/` are not. They are based on the houses in *Game of Thrones*, belong to their owners, and are included for fun in a fan project. Pennant is not affiliated with or endorsed by HBO or George R. R. Martin.
