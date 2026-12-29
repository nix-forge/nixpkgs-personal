import CoreGraphics

/// Joins the lines that a page only broke because they reached its edge.
///
/// A wrapped line has no room left for the first word of the next line. The end
/// of a paragraph, a heading or a label usually has.
struct Paragraphs {
  private let character: CGFloat
  private let rightToLeft: Bool
  /// Lines that are all shorter have not reached an edge. Without a limit, every
  /// line of a signature would seem to.
  private let leastWidth: CGFloat
  private let isJustified: Bool

  /// Takes the boxes of all lines in a block, which must not be empty, and the
  /// size of a typical line and character in it.
  init(block: [CGRect], height: CGFloat, character: CGFloat, rightToLeft: Bool) {
    self.character = character
    self.rightToLeft = rightToLeft
    let widest = block.map(\.width).max() ?? 0
    leastWidth = max(12 * height, 0.5 * widest)
    // The last line of a paragraph is short in justified text too.
    let ends = block.map { Self.end(of: $0, rightToLeft: rightToLeft) }
    let edge = ends.max() ?? 0
    let full = ends.count { edge - $0 < character }
    isJustified = full > 2 && full * 2 >= ends.count
  }

  /// Takes lines without an empty one between them.
  func join(_ lines: [TextLayout.Line]) -> [String] {
    let edge = lines.map { end(of: $0) }.max() ?? 0
    let widest = lines.map(\.box.width).max() ?? 0
    var output: [String] = []
    for (index, line) in lines.enumerated() {
      // A small letter is a sign of a wrapped line, so narrow columns are safe.
      let least = (line.text.first?.isLowercase == true ? 0.7 : 1) * leastWidth
      if widest >= least, let text = output.last,
        continues(lines[index - 1], in: line, edge: edge)
      {
        output[output.count - 1] = join(text, line.text)
      } else {
        output.append(line.indentedText)
      }
    }
    return output
  }

  private func continues(
    _ line: TextLayout.Line, in next: TextLayout.Line, edge: CGFloat
  ) -> Bool {
    guard isProse(line), isProse(next), !hasMarker(next), !isSetIn(next, after: line),
      !differInSize(line, next)
    else { return false }
    let word =
      next.text.first.map(isUnspaced) == true ? 1 : next.text.prefix { !$0.isWhitespace }.count
    // One character for the space before the word, and one for measuring error.
    return edge - end(of: line) < CGFloat(word + 2) * character
  }

  private func join(_ text: String, _ next: String) -> String {
    guard let last = text.last, let first = next.first else { return text + next }
    if isUnspaced(last), isUnspaced(first) { return text + next }
    guard "-—".contains(last), let previous = text.dropLast().last, !previous.isWhitespace else {
      return text + " " + next
    }
    // Justified text splits words. Other text ends a line with a hyphen that
    // belongs to the word, as in "well-known".
    let isSplit = isJustified && last == "-" && previous.isLetter && first.isLowercase
    return (isSplit ? String(text.dropLast()) : text) + next
  }

  /// The position where a line ends, growing in the direction of reading.
  private func end(of line: TextLayout.Line) -> CGFloat {
    Self.end(of: line.box, rightToLeft: rightToLeft)
  }

  private static func end(of box: CGRect, rightToLeft: Bool) -> CGFloat {
    rightToLeft ? -box.minX : box.maxX
  }

  /// Whether no wide gap separates the cells of a line, except after a marker.
  private func isProse(_ line: TextLayout.Line) -> Bool {
    let cells = rightToLeft ? line.cells.reversed() : line.cells
    let gaps = zip(cells, cells.dropFirst()).map {
      rightToLeft ? $0.box.minX - $1.box.maxX : $1.box.minX - $0.box.maxX
    }
    return gaps.dropFirst(hasMarker(line) ? 1 : 0).allSatisfy { $0 < 3 * character }
  }

  /// A paragraph can start with a line that is set in. The lines below a list
  /// marker are set in too, but belong to it.
  private func isSetIn(_ line: TextLayout.Line, after other: TextLayout.Line) -> Bool {
    let indent = rightToLeft ? other.box.maxX - line.box.maxX : line.box.minX - other.box.minX
    return indent > 1.2 * character && !hasMarker(other)
  }

  /// Whether one line is a heading of the other. Height and width of a line both
  /// depend on its letters, so only a difference in both counts, and none for a
  /// few letters.
  private func differInSize(_ a: TextLayout.Line, _ b: TextLayout.Line) -> Bool {
    func differ(_ a: CGFloat, _ b: CGFloat) -> Bool { max(a, b) > 1.25 * min(a, b) }
    return min(a.text.count, b.text.count) > 5 && differ(a.box.height, b.box.height)
      && differ(a.box.width / CGFloat(a.text.count), b.box.width / CGFloat(b.text.count))
  }

  /// Whether a line starts with a bullet, or a label such as "2.", "(a)" or "[3]".
  private func hasMarker(_ line: TextLayout.Line) -> Bool {
    let marker = line.text.prefix { !$0.isWhitespace }
    if marker.count == 1, "•◦▪‣·●○■-–—*".contains(marker) { return true }
    guard let end = marker.last, ".)]".contains(end) else { return false }
    let label = marker.dropLast().drop { "([".contains($0) }
    return label.count < 4 && label.first?.isNumber == true && label.allSatisfy(\.isNumber)
      || label.count == 1 && label != "I"
  }

  /// Whether a script writes no spaces between words, as Chinese and Japanese.
  private func isUnspaced(_ character: Character) -> Bool {
    let value = character.unicodeScalars.first?.value ?? 0
    return (0x3000...0x30FF).contains(value) || (0x3400...0x9FFF).contains(value)
      || (0xF900...0xFAFF).contains(value) || (0xFF00...0xFF65).contains(value)
  }
}
