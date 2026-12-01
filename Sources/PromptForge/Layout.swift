import CoreGraphics

extension FlowLayout {
    /// Pure row-wrapping math for FlowLayout, kept out of the view file so it is unit-tested.
    static func arrange(_ sizes: [CGSize], width: CGFloat, spacing: CGFloat) -> (origins: [CGPoint], size: CGSize) {
        var origins: [CGPoint] = []
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, maxX: CGFloat = 0
        for s in sizes {
            if x > 0 && x + s.width > width { x = 0; y += rowHeight + spacing; rowHeight = 0 }
            origins.append(CGPoint(x: x, y: y))
            maxX = max(maxX, x + s.width)
            x += s.width + spacing
            rowHeight = max(rowHeight, s.height)
        }
        return (origins, CGSize(width: maxX, height: y + rowHeight))
    }
}

extension KitSlider {
    /// Pure drag math: the value for a pointer at `x` on a track `width` wide, clamped to `range`.
    static func value(at x: CGFloat, width: CGFloat, in range: ClosedRange<Double>) -> Double {
        guard width > 0 else { return range.lowerBound }
        return range.lowerBound + Double(min(max(x / width, 0), 1)) * (range.upperBound - range.lowerBound)
    }

    /// Where `value` sits on the track, 0 to 1.
    static func fraction(of value: Double, in range: ClosedRange<Double>) -> CGFloat {
        let span = range.upperBound - range.lowerBound
        guard span > 0 else { return 0 }
        return CGFloat(min(max((value - range.lowerBound) / span, 0), 1))
    }
}

extension Dictation {
    /// The draft while dictating: what was there when recording started, then the transcript so far.
    static func merged(_ base: String, _ spoken: String) -> String {
        guard let last = base.last, !spoken.isEmpty else { return base + spoken }
        return base + (last.isWhitespace ? "" : " ") + spoken
    }
}
