import Vision

/// Returns the pieces of text in an image and where they are.
///
/// Vision blocks its thread, for a minute while it compiles a model, so this
/// never runs on the main actor.
@concurrent func recognizeText(in image: CGImage) async throws -> [Fragment] {
  // Vision refuses anything smaller, which a slip of the pointer can select.
  guard min(image.width, image.height) > 2 else { return [] }
  let handler = VNImageRequestHandler(cgImage: image)
  let size = CGSize(width: image.width, height: image.height)
  var fragments: [Fragment] = []
  for (vertical, own) in tiles(along: size.height) {
    var row: [Fragment] = []
    for (horizontal, _) in tiles(along: size.width) {
      let tile = CGRect(
        x: horizontal.lowerBound, y: vertical.lowerBound,
        width: horizontal.upperBound - horizontal.lowerBound,
        height: vertical.upperBound - vertical.lowerBound)
      // Vision also reports overlapping parts of a line within one tile. The
      // boxes of tilted lines overlap there too, but not their centers, and
      // those of a fraction do, but not their letters.
      var read: [Fragment] = []
      for fragment in try recognizeFragments(in: tile, of: size, with: handler) {
        func isPart(_ other: Fragment) -> Bool {
          isSameText(other, fragment, within: 0.25) && joined(other, fragment).agree
        }
        let parts = row.filter { isSameText($0, fragment, within: 0.5) } + read.filter(isPart)
        row.removeAll { isSameText($0, fragment, within: 0.5) }
        read.removeAll(where: isPart)
        read.append(parts.reduce(fragment) { joined($0, $1).whole })
      }
      row += read
    }
    let earlier = fragments
    fragments += row.filter { fragment in
      // Two rows of tiles can place the same line slightly differently. The
      // tolerance keeps a line that each leaves to the other, and the search
      // drops a copy.
      let center = CGPoint(x: fragment.box.midX, y: fragment.box.midY)
      let tolerance = 0.25 * fragment.box.height
      return center.y > own.lowerBound - tolerance && center.y < own.upperBound
        && !earlier.contains { $0.box.contains(center) }
    }
  }
  return fragments
}

/// Cuts one side of an image into overlapping tiles, each with the range of
/// positions that belong to it.
///
/// Whether Vision finds text depends on its size relative to the longer side of
/// the input. In inputs above the largest tile, it misses short lines of 11 to
/// 13 point text, and sometimes all of them. This is measured on macOS 27.3.
private func tiles(
  along side: CGFloat
) -> [(span: Range<CGFloat>, own: Range<CGFloat>)] {
  let largest: CGFloat = 1280
  // Room for one line of large text, and for enough letters to join a line.
  let overlap: CGFloat = 160
  guard side > largest else { return [(0..<side, -.infinity..<(.infinity))] }
  let count = ((side - overlap) / (largest - overlap)).rounded(.up)
  let step = (side - overlap) / count
  return stride(from: 0, to: count, by: 1).map { index in
    let start = index * step
    let middle = start + overlap / 2
    return (
      start..<(start + step + overlap),
      (index == 0 ? -.infinity : middle)..<(index == count - 1 ? .infinity : middle + step)
    )
  }
}

/// Reads one tile. It is a region of interest because Vision can read past the
/// end of the pixels of a cropped image, and crash.
private func recognizeFragments(
  in tile: CGRect, of size: CGSize, with handler: VNImageRequestHandler
) throws -> [Fragment] {
  let request = VNRecognizeTextRequest()
  request.recognitionLevel = .accurate
  request.automaticallyDetectsLanguage = true
  // Correction changes code and identifiers, and does not improve prose.
  request.usesLanguageCorrection = false
  // Vision uses fractions with the origin at the bottom left: of the image
  // here, and of the tile in the results. It refuses a region that rounding
  // puts outside of the image.
  request.regionOfInterest = CGRect(
    x: tile.minX / size.width, y: 1 - tile.maxY / size.height,
    width: tile.width / size.width, height: tile.height / size.height
  ).intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
  try handler.perform([request])
  return (request.results ?? []).compactMap { observation in
    guard let text = observation.topCandidates(1).first?.string else { return nil }
    let box = observation.boundingBox
    return Fragment(
      text: repairingScript(of: text),
      box: CGRect(
        x: tile.minX + box.minX * tile.width, y: tile.minY + (1 - box.maxY) * tile.height,
        width: box.width * tile.width, height: box.height * tile.height))
  }
}

/// Whether two fragments hold the same text, or two parts of it that overlap.
/// Their centers must be closer than a share of the line height.
private func isSameText(_ a: Fragment, _ b: Fragment, within lines: CGFloat) -> Bool {
  let height = min(a.box.height, b.box.height)
  let overlap = min(a.box.maxX, b.box.maxX) - max(a.box.minX, b.box.minX)
  return overlap > 0.3 * height && abs(a.box.midY - b.box.midY) < lines * height
}

/// Joins two parts of a line where their letters agree. The letters next to a
/// cut are often wrong, so a long common run counts for more than its distance
/// from where the positions put the second part. The distance matters most when
/// large text leaves few letters in the overlap, or letters repeat. Without any
/// agreement, the cut is in the middle of the overlap.
private func joined(_ a: Fragment, _ b: Fragment) -> (whole: Fragment, agree: Bool) {
  let (left, right) = a.box.minX <= b.box.minX ? (a, b) : (b, a)
  guard right.box.maxX > left.box.maxX else { return (left, true) }
  let overlap = left.box.maxX - right.box.minX
  func overlapCount(_ fragment: Fragment) -> CGFloat {
    overlap / fragment.box.width * CGFloat(fragment.text.count)
  }
  let (first, second) = TextLayout.isRightToLeft(left.text) ? (right, left) : (left, right)
  let (start, end) = (Array(first.text), Array(second.text))
  let counts = (overlapCount(first), overlapCount(second))
  let from = max(0, start.count - Int(counts.0.rounded(.up)) - 2)
  let to = min(end.count, Int(counts.1.rounded(.up)) + 2)
  // Where the positions start the second part in the first one. The two parts
  // disagree when one of them has wider letters, as in capitals or Japanese.
  let earliest = CGFloat(start.count) - max(counts.0, counts.1)
  let latest = CGFloat(start.count) - min(counts.0, counts.1)
  var best = (score: CGFloat(0), start: (from + start.count) / 2, end: to / 2)
  for i in from..<start.count {
    for j in 0..<to {
      let length = zip(start[i...], end[j..<to]).prefix { $0 == $1 }.count
      let position = CGFloat(i - j)
      let distance = max(0, earliest - position, position - latest)
      let score = 2 * CGFloat(length) - 2.5 * distance
      if length > 0, score > best.score { best = (score, i, j) }
    }
  }
  let text = String(start[..<best.start] + end[best.end...])
  return (Fragment(text: text, box: left.box.union(right.box)), best.score > 0)
}

/// Letters from other scripts that language detection confuses with ASCII.
private let lookalikes = Dictionary(
  uniqueKeysWithValues: zip(
    "аеіорсухАВЕЗКМНОРСТУХー".unicodeScalars,
    "aeiopcyxABE3KMHOPCTYX-".unicodeScalars))

/// Puts back the ASCII letter where detection chose a Cyrillic "і" for "i" or a
/// Japanese "ー" for "-". Such code looks right and does not compile. Text that
/// really uses the script has other letters from it and stays as it is.
private func repairingScript(of text: String) -> String {
  let scalars = text.unicodeScalars
  let hasLatin = scalars.contains { $0.isASCII && $0.properties.isAlphabetic }
  let isForeign = scalars.contains {
    $0.value > 0x24F && $0.properties.isAlphabetic && lookalikes[$0] == nil
  }
  guard hasLatin, !isForeign else { return text }
  return String(String.UnicodeScalarView(scalars.map { lookalikes[$0] ?? $0 }))
}
