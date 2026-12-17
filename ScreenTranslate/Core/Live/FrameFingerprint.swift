import CoreGraphics

/// 영역 캡처의 축소 회색조 지문 — 직전 프레임과 거의 같으면(일시정지·게임 메뉴) 글자 인식을 건너뛴다.
/// 평균이 아니라 **칸마다** 비교한다: 자막은 영역의 일부만 바뀌어서 평균으로는 변화가 묻힌다.
/// 2026-12-17：全屏/大框小说模式（如高近 1000px）下，原先固定 48×12 每格高达 80px，
/// 末尾新打出的几个细字会被平均掉导致误判画面没动；改为按宽高比自适应网格（宽 96、高 24~64）。
nonisolated struct FrameFingerprint: Equatable, Sendable {
    static let gridWidth = 96
    static let minGridHeight = 24
    static let maxGridHeight = 64

    let width: Int
    let height: Int
    let luma: [UInt8]

    init?(image: CGImage) {
        guard image.width > 0, image.height > 0 else { return nil }
        let gridWidth = Self.gridWidth
        let scaledHeight = Int((Double(gridWidth) * Double(image.height) / Double(image.width)).rounded())
        let gridHeight = min(max(scaledHeight, Self.minGridHeight), Self.maxGridHeight)

        var pixels = [UInt8](repeating: 0, count: gridWidth * gridHeight)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress, width: gridWidth, height: gridHeight,
                bitsPerComponent: 8, bytesPerRow: gridWidth,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
            ) else { return false }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: gridWidth, height: gridHeight))
            return true
        }
        guard drawn else { return nil }
        self.width = gridWidth
        self.height = gridHeight
        self.luma = pixels
    }

    /// 모든 칸의 밝기 차가 tolerance 이하이면 같은 화면으로 본다
    func isNearlyIdentical(to other: FrameFingerprint, tolerance: UInt8 = 8) -> Bool {
        guard width == other.width, height == other.height, luma.count == other.luma.count else { return false }
        for index in luma.indices where abs(Int(luma[index]) - Int(other.luma[index])) > Int(tolerance) {
            return false
        }
        return true
    }
}
