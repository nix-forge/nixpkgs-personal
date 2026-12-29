import CoreGraphics

/// Text recognized in one place on the image. The box is in pixels, with its
/// origin at the top left.
struct Fragment {
  let text: String
  let box: CGRect
}

/// What happens to the lines of the image in the text.
enum TextFormat: String {
  /// Every line stays a line, which code, lists and tables need.
  case lines
  /// Wrapped lines become one, for pasting prose.
  case paragraphs
}

/// Turns recognized fragments into the text a person would have typed.
///
/// The image is cut into blocks that are read one after the other, such as the
/// columns of an article, or a sidebar and its content. Inside a block,
/// fragments level with each other share a line of text. Only positions decide
/// the order, because Vision reports table cells column by column.
enum TextLayout {
  static func text(from fragments: [Fragment], as format: TextFormat) -> String {
    let fragments = fragments.filter { !$0.text.allSatisfy(\.isWhitespace) }
    guard !fragments.isEmpty else { return "" }
    let rightToLeft = fragments.count { isRightToLeft($0.text) } * 2 > fragments.count
    return blocks(in: rows(of: fragments), rightToLeft: rightToLeft)
      .map { render($0, as: format, rightToLeft: rightToLeft) }
      .joined(separator: "\n\n")
  }

  // MARK: Rows

  /// Fragments on one line, from left to right. There is at least one.
  private struct Row {
    let cells: [Fragment]
    let box: CGRect

    init(_ cells: [Fragment]) {
      self.cells = cells.sorted { $0.box.minX < $1.box.minX }
      box = cells.dropFirst().reduce(cells[0].box) { $0.union($1.box) }
    }
  }

  /// Rows from top to bottom. A fragment joins the current row when their
  /// centers are closer than half a line, which neighboring lines never are.
  private static func rows(of fragments: some Sequence<Fragment>) -> [Row] {
    var rows: [Row] = []
    var cells: [Fragment] = []
    var center: CGFloat = 0
    for fragment in fragments.sorted(by: { $0.box.midY < $1.box.midY }) {
      if let first = cells.first,
        fragment.box.midY - center >= 0.5 * min(fragment.box.height, first.box.height)
      {
        rows.append(Row(cells))
        cells = []
      }
      cells.append(fragment)
      center += (fragment.box.midY - center) / CGFloat(cells.count)
    }
    if !cells.isEmpty { rows.append(Row(cells)) }
    return rows
  }

  // MARK: Blocks

  private static func blocks(in rows: [Row], rightToLeft: Bool) -> [[Row]] {
    // Far more than a full screen of text needs. Thousands of scattered
    // fragments could otherwise take minutes or overflow the stack. Rows that
    // are not searched stay together.
    var effort = 5_000_000
    let deepest = 64

    func split(_ rows: [Row], depth: Int) -> [[Row]] {
      guard rows.count > 1, depth < deepest else { return [rows] }
      if let (left, right) = columns(in: rows, effort: &effort) {
        return (rightToLeft ? [right, left] : [left, right])
          .flatMap { split($0, depth: depth + 1) }
      }
      // A heading above columns hides them. Look again on both sides of the
      // widest vertical gap, and keep the rows together when neither side has
      // columns. Evenly spaced rows, such as a log, have no heading.
      let gaps = zip(rows, rows.dropFirst()).map { $1.box.minY - $0.box.maxY }
      guard let widest = gaps.indices.max(by: { gaps[$0] < gaps[$1] }),
        gaps[widest] > median(gaps) + 0.3 * median(rows.map(\.box.height))
      else { return [rows] }
      let parts = [rows[...widest], rows[(widest + 1)...]]
        .flatMap { split(Array($0), depth: depth + 1) }
      return parts.count > 2 ? parts : [rows]
    }
    return split(rows, depth: 0)
  }

  /// Splits rows at the first empty vertical strip whose two sides are read
  /// separately. Stops looking when the effort is used up.
  private static func columns(
    in rows: [Row], effort: inout Int
  ) -> (left: [Row], right: [Row])? {
    let fragments = rows.flatMap(\.cells).sorted { $0.box.minX < $1.box.minX }
    let height = median(fragments.map(\.box.height))
    var edge = fragments[0].box.maxX
    for (index, fragment) in fragments.enumerated() where effort > 0 {
      if fragment.box.minX - edge > 0.8 * height {
        let left = self.rows(of: fragments[..<index])
        let right = self.rows(of: fragments[index...])
        if areSeparate(left, right, lineHeight: height) { return (left, right) }
        effort -= fragments.count + left.count * right.count
      }
      edge = max(edge, fragment.box.maxX)
    }
    return nil
  }

  /// Whether two sides are columns of their own rather than cells of common
  /// rows. Cells sit level with each other. Columns do not, or both of them hold
  /// long lines.
  private static func areSeparate(_ left: [Row], _ right: [Row], lineHeight: CGFloat) -> Bool {
    let (few, many) = left.count < right.count ? (left, right) : (right, left)
    var beside = 0
    var level = 0
    for row in few {
      func isNear(_ other: Row, within lines: CGFloat) -> Bool {
        abs(other.box.midY - row.box.midY) < lines * max(other.box.height, row.box.height)
      }
      let near = many.filter { isNear($0, within: 0.5) }
      if !near.isEmpty { beside += 1 }
      if near.count == 1, isNear(near[0], within: 0.25) { level += 1 }
    }
    if beside * 4 < few.count { return false }
    if Double(level) < 0.7 * Double(few.count) { return true }
    return few.count > 1
      && [left, right].allSatisfy { side in
        median(side.flatMap(\.cells).map(\.box.width)) > 10 * lineHeight
      }
  }

  // MARK: Rendering

  /// The text of a row. The cells run from left to right.
  struct Line {
    let cells: [Fragment]
    let box: CGRect
    let indent: Int
    let text: String

    var indentedText: String { String(repeating: " ", count: indent) + text }
  }

  private static func render(
    _ rows: [Row], as format: TextFormat, rightToLeft: Bool
  ) -> String {
    let height = max(1, median(rows.map(\.box.height)))
    let character = max(
      1, median(rows.flatMap(\.cells).map { $0.box.width / CGFloat($0.text.count) }))
    let left = rows.map(\.box.minX).min() ?? 0
    func column(of cell: Fragment) -> Int { Int(((cell.box.minX - left) / character).rounded()) }

    // Tabs paste into a spreadsheet, but only line up when no cell is missing.
    // Spaces keep the positions of everything else, such as a terminal listing.
    let isTable =
      rows.count > 1 && rows[0].cells.count > 1
      && rows.allSatisfy { $0.cells.count == rows[0].cells.count }
    let keepsIndent =
      !rightToLeft && !isTable && !isCenteredOrTrailing(rows, tolerance: 1.5 * character)

    // Paragraphs make some line distances larger and none smaller, so the lower
    // quartile is the spacing of plain lines, however loose it is.
    let steps = zip(rows, rows.dropFirst()).map { $1.box.midY - $0.box.midY }
    let spacing = max(1, min(steps.sorted().dropFirst(steps.count / 4).first ?? 0, 3 * height))

    let paragraphs = Paragraphs(
      block: rows.map(\.box), height: height, character: character, rightToLeft: rightToLeft)

    var output = ""
    /// The lines since the last empty one.
    var lines: [Line] = []
    func endLines() {
      let texts =
        switch format {
        case .lines: lines.map(\.indentedText)
        case .paragraphs: paragraphs.join(lines)
        }
      output += texts.joined(separator: "\n")
      lines = []
    }
    var indent = 0
    for (index, row) in rows.enumerated() {
      if index > 0 {
        let size = (rows[index - 1].box.height + row.box.height) / (2 * height)
        let ratio = steps[index - 1] / (spacing * max(1, size))
        if ratio > 1.3 {
          endLines()
          output += ratio < 2.5 ? "\n\n" : "\n\n\n"
        }
      }
      // One column is measuring error. A jump of many is a position on the
      // screen, not an indent.
      let start = column(of: row.cells[0])
      indent = keepsIndent && start > 1 && start - indent <= 20 ? start : 0
      var text = ""
      var width = indent
      for (index, cell) in (rightToLeft ? row.cells.reversed() : row.cells).enumerated() {
        if index > 0 {
          let gap = isTable || rightToLeft ? 1 : max(1, column(of: cell) - width)
          text += String(repeating: isTable ? "\t" : " ", count: gap)
          width += gap
        }
        text += cell.text
        width += cell.text.count
      }
      lines.append(Line(cells: row.cells, box: row.box, indent: indent, text: text))
    }
    endLines()
    return output
  }

  private static func isCenteredOrTrailing(_ rows: [Row], tolerance: CGFloat) -> Bool {
    func areLevel(_ values: [CGFloat]) -> Bool {
      (values.max() ?? 0) - (values.min() ?? 0) < tolerance
    }
    return areLevel(rows.map(\.box.midX)) || areLevel(rows.map(\.cells[0].box.maxX))
  }

  // MARK: Helpers

  /// The values must not be empty.
  private static func median(_ values: [CGFloat]) -> CGFloat {
    values.sorted()[values.count / 2]
  }

  /// The first letter with a direction decides, as in the Unicode bidirectional
  /// algorithm.
  static func isRightToLeft(_ text: String) -> Bool {
    let letter = text.unicodeScalars.first(where: \.properties.isAlphabetic)?.value ?? 0
    return (0x0590...0x08FF).contains(letter) || (0xFB1D...0xFEFC).contains(letter)
  }
}
