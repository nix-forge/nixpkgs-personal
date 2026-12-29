# OCR Capture

Press a shortcut, select part of the screen, and paste its text. OCR Capture
shows the selection of Shift-Command-4, reads the text on the Mac with Apple's
Vision framework, puts it on the clipboard and quits. Press Space to pick a
window, or Escape to cancel. A short notice reports the result.

It needs macOS 26 or newer. It has no settings, no history and no network code.

## Use

Bind a shortcut to this command, with the path of the installed copy:

```sh
/usr/bin/open -g -a "$HOME/Applications/OCR Capture.app"
```

Lines stay as they are on the screen. To join the wrapped lines of prose into
paragraphs, bind a second shortcut to the same command with an address:

```sh
/usr/bin/open -g -a "$HOME/Applications/OCR Capture.app" ocr-capture:paragraphs
```

The latest press decides, so pressing the other shortcut before the text is
copied changes the format.

Always start it with `open`. macOS would check the Screen Recording permission
of the calling application if the executable were started directly.

The first use asks for the Screen Recording permission. Allow it in System
Settings, then press the shortcut again. macOS ties the permission to the code
signature. This package signs ad hoc, so macOS can ask again after an update
unless the installed copy is signed with a stable certificate.

The first capture after installation or a macOS update can take up to a minute,
because Vision prepares its models.

## Behavior

- Only text goes to the clipboard, and only when some was found. The image is
  in a private temporary folder until it is read. As with Shift-Command-4,
  holding Control while finishing the selection copies the image instead.

- Columns are read one after the other. Tabs separate the cells of a table
  without gaps, and spaces those of other listings. Indentation and empty lines
  are kept.

- Paragraphs are found by the room left at the end of each line, so short lines
  such as labels can be joined by mistake. Entries without a number whose later
  lines are set in, as in some bibliographies, stay split. In justified text, a
  hyphen at the end of a line is taken for a split word, which turns a split
  "well-known" into "wellknown".

- Vision cannot read Hebrew, often misses a line that holds only a brace, and
  confuses symbols such as ⌘ and ⇧.

- On a display that is not Retina, a dense page of 11 point text can lose a
  quarter of its words. Zoom in before the capture.

- Check long runs of one character, such as the zeros in a hash. Vision can
  miscount them.

- Captures wider or taller than 1280 pixels are read in overlapping parts. Lines
  of very large or tilted text can have errors where the parts meet.

- Strongly tilted text, such as a photographed page, can lose lines.

- A log with a wide gap before its messages can come out as two columns.

- Recognition stops with a notice after two minutes. The log has the reason for
  a failure, but never the text:

  ```sh
  /usr/bin/log show --last 5m --predicate 'subsystem == "dev.ianmh.OCRCapture"'
  ```

## Check after a change

A build cannot test the parts that need a person at the Mac:

1. The shortcut starts a region selection, and the front application keeps focus.
2. A region and a window both copy their text. Escape changes nothing.
3. The notice is readable in light and dark mode, over a full-screen application and on a second display.
4. A second press during the selection starts no other one. A press while the result is shown starts a new selection.
