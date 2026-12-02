import SwiftUI

struct WaveformBarsView: View {
    let seed: Int
    let color: Color
    var barCount: Int = 28

    var body: some View {
        GeometryReader { geo in
            let w = max(2.0, (geo.size.width - CGFloat(barCount - 1) * 1.5) / CGFloat(barCount))
            HStack(alignment: .center, spacing: 1.5) {
                ForEach(0..<barCount, id: \.self) { i in
                    let norm = pseudoAmp(index: i, seed: seed)
                    RoundedRectangle(cornerRadius: 1)
                        .fill(color.opacity(0.85))
                        .frame(width: w, height: max(4, geo.size.height * norm))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        }
    }

    private func pseudoAmp(index: Int, seed: Int) -> CGFloat {
        let val = abs(sin(Double(index * 17 + seed * 31) * 0.43) * cos(Double(index * 7 + seed) * 0.21))
        return CGFloat(0.18 + 0.78 * val)
    }
}

struct MidiPreviewStrip: View {
    let notes: [MidiNoteModel]
    let totalBeats: Double
    let color: Color

    var body: some View {
        GeometryReader { geo in
            let span = max(1.0, totalBeats)
            ZStack(alignment: .topLeading) {
                ForEach(notes.prefix(48)) { note in
                    let x = CGFloat(note.startBeat / span) * geo.size.width
                    let w = max(3, CGFloat(note.durationBeats / span) * geo.size.width - 1)
                    let pitchNorm = 1.0 - Double(max(36, min(84, note.midiNote)) - 36) / 48.0
                    let y = CGFloat(pitchNorm) * max(4, geo.size.height - 6)
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(color)
                        .frame(width: w, height: 3.5)
                        .offset(x: x, y: y)
                }
            }
        }
    }
}

struct PeakMeterBar: View {
    let level: Float // 0..1
    var vertical: Bool = false

    var body: some View {
        GeometryReader { geo in
            let segments = 12
            if vertical {
                VStack(spacing: 2) {
                    ForEach((0..<segments).reversed(), id: \.self) { idx in
                        let threshold = Float(idx) / Float(segments)
                        RoundedRectangle(cornerRadius: 1.5)
                            .fill(level > threshold ? segmentColor(idx: idx, total: segments) : DrAudioTheme.panel)
                    }
                }
            } else {
                HStack(spacing: 2) {
                    ForEach(0..<segments, id: \.self) { idx in
                        let threshold = Float(idx) / Float(segments)
                        RoundedRectangle(cornerRadius: 1.5)
                            .fill(level > threshold ? segmentColor(idx: idx, total: segments) : DrAudioTheme.panel)
                    }
                }
            }
        }
    }

    private func segmentColor(idx: Int, total: Int) -> Color {
        let ratio = Double(idx) / Double(total)
        if ratio > 0.82 { return DrAudioTheme.recordRed }
        if ratio > 0.62 { return DrAudioTheme.amber }
        return DrAudioTheme.playGreen
    }
}

struct RotaryKnobView: View {
    let title: String
    @Binding var value: Float
    let range: ClosedRange<Float>
    let accent: Color
    var formatString: String = "%.0f"
    var displayMultiplier: Float = 1.0

    @State private var dragStartValue: Float? = nil

    private var normalized: Double {
        Double((value - range.lowerBound) / max(0.0001, range.upperBound - range.lowerBound))
    }

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                Circle()
                    .trim(from: 0.15, to: 0.85)
                    .stroke(DrAudioTheme.panel, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(90))

                Circle()
                    .trim(from: 0.15, to: 0.15 + 0.70 * normalized)
                    .stroke(accent, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(90))

                Circle()
                    .fill(DrAudioTheme.surfaceElevated)
                    .padding(6)

                Text(String(format: formatString, value * displayMultiplier))
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundColor(DrAudioTheme.textPrimary)
            }
            .frame(width: 60, height: 60)
            .contentShape(Rectangle())
            .highPriorityGesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        if dragStartValue == nil { dragStartValue = value }
                        let span = range.upperBound - range.lowerBound
                        let delta = Float((-gesture.translation.height + gesture.translation.width * 0.5) / 160.0) * span
                        value = min(range.upperBound, max(range.lowerBound, (dragStartValue ?? value) + delta))
                    }
                    .onEnded { _ in dragStartValue = nil }
            )

            Text(title)
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(DrAudioTheme.textSecondary)
                .lineLimit(1)
        }
    }
}
