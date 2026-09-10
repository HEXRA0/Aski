import SwiftUI

public struct MiniWaveformView: View {
    let isPlaying: Bool
    let color: Color

    @State private var heights: [CGFloat] = [6, 12, 16, 8]
    @State private var timer: Timer?

    public init(isPlaying: Bool, color: Color = .green) {
        self.isPlaying = isPlaying
        self.color = color
    }

    public var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<4, id: \.self) { index in
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(color)
                    .frame(width: 2.5, height: isPlaying ? heights[index] : 4)
                    .animation(
                        isPlaying
                            ? .easeInOut(duration: 0.25).repeatForever().delay(Double(index) * 0.08)
                            : .easeInOut(duration: 0.2),
                        value: heights[index]
                    )
            }
        }
        .frame(height: 18)
        .onAppear {
            if isPlaying {
                startAnimation()
            }
        }
        .onChange(of: isPlaying) { _, playing in
            if playing {
                startAnimation()
            } else {
                timer?.invalidate()
                timer = nil
                heights = [4, 4, 4, 4]
            }
        }
        .onDisappear {
            timer?.invalidate()
            timer = nil
        }
    }

    private func startAnimation() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { _ in
            let targets: [CGFloat] = [
                CGFloat.random(in: 4...14),
                CGFloat.random(in: 8...18),
                CGFloat.random(in: 10...20),
                CGFloat.random(in: 4...16)
            ]
            withAnimation(.easeInOut(duration: 0.22)) {
                heights = targets
            }
        }
    }
}
