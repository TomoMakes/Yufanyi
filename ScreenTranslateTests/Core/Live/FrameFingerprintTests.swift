import CoreGraphics
import Testing
@testable import ScreenTranslate

/// 화면 지문 — 직전 프레임과 거의 같으면 글자 인식을 건너뛴다.
@Suite struct FrameFingerprintTests {

    @Test("the same frame is identical")
    func sameFrame() throws {
        let a = try #require(FrameFingerprint(image: TestImages.block(at: 10)))
        let b = try #require(FrameFingerprint(image: TestImages.block(at: 10)))
        #expect(a.isNearlyIdentical(to: b))
    }

    @Test("tiny brightness noise counts as the same frame")
    func toleratesNoise() throws {
        let a = try #require(FrameFingerprint(image: TestImages.gray(100)))
        let b = try #require(FrameFingerprint(image: TestImages.gray(104)))
        #expect(a.isNearlyIdentical(to: b))
    }

    @Test("text moving to another place is a different frame")
    func detectsLocalChange() throws {
        let a = try #require(FrameFingerprint(image: TestImages.block(at: 10)))
        let b = try #require(FrameFingerprint(image: TestImages.block(at: 60)))
        #expect(!a.isNearlyIdentical(to: b))
    }

    @Test("a large brightness change is a different frame")
    func detectsGlobalChange() throws {
        let a = try #require(FrameFingerprint(image: TestImages.gray(50)))
        let b = try #require(FrameFingerprint(image: TestImages.gray(200)))
        #expect(!a.isNearlyIdentical(to: b))
    }

    @Test("a few newly typed characters inside a tall full-screen NVL box count as a changed frame")
    func detectsSmallTypedCharsInTallNVLFrame() throws {
        func makeTallNVL(withTailChars: Bool) -> CGImage {
            let width = 1600, height = 900
            let ctx = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
            )!
            ctx.setFillColor(gray: 0.16, alpha: 1)
            ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
            // 模拟已打完的第一行文字
            ctx.setFillColor(gray: 0.85, alpha: 1)
            ctx.fill(CGRect(x: 80, y: 780, width: 1200, height: 28))
            if withTailChars {
                // 模拟第二行新打出的 4 个字（如「りえない』」），仅占整屏极小面积
                ctx.fill(CGRect(x: 80, y: 700, width: 110, height: 28))
            }
            return ctx.makeImage()!
        }

        let before = try #require(FrameFingerprint(image: makeTallNVL(withTailChars: false)))
        let after = try #require(FrameFingerprint(image: makeTallNVL(withTailChars: true)))
        #expect(before.height > 24)
        #expect(!before.isNearlyIdentical(to: after))
    }
}
