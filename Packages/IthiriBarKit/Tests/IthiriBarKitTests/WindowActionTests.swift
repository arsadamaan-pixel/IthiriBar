import Foundation
import Testing
@testable import IthiriBarKit

@Suite("Windows")
struct WindowActionTests {
    private let visible = CGRect(x: 0, y: 34, width: 1511, height: 901)

    @Test func halvesAndCornersFillTheDisplayWithoutOverlap() throws {
        let size = CGSize(width: 500, height: 400)
        for (parts, gap) in [([WindowAction.leftHalf, .rightHalf], 0.0), ([.topHalf, .bottomHalf], 0), ([.topLeft, .topRight, .bottomLeft, .bottomRight], 0)] {
            let frames = try parts.map { try #require($0.frame(in: visible, size: size, gap: gap)) }
            #expect(frames.reduce(CGRect.null) { $0.union($1) } == visible)
            #expect(frames.reduce(0) { $0 + $1.width * $1.height } == visible.width * visible.height)
        }
    }

    @Test func theGapIsTheSameAtTheEdgeAndBetween() throws {
        let area = CGRect(x: -1920, y: -200, width: 1920, height: 1000)
        let left = try #require(WindowAction.leftHalf.frame(in: area, size: .zero, gap: 10)), right = try #require(WindowAction.rightHalf.frame(in: area, size: .zero, gap: 10))
        #expect(left.minX == -1910 && left.minY == -190 && left.height == 980)
        #expect(right.minX - left.maxX == 10 && right.maxX == -10)
    }

    @Test func centerKeepsTheSizeUnlessTooLarge() {
        #expect(WindowAction.center.frame(in: CGRect(x: 0, y: 0, width: 1000, height: 800), size: CGSize(width: 400, height: 200)) == CGRect(x: 300, y: 300, width: 400, height: 200))
        #expect(WindowAction.center.frame(in: CGRect(x: 0, y: 0, width: 1000, height: 800), size: CGSize(width: 4000, height: 2000)) == CGRect(x: 0, y: 0, width: 1000, height: 800))
    }

    @Test func thePointerChoosesADirection() {
        let start = CGPoint(x: 100, y: 100)
        func at(_ x: CGFloat, _ y: CGFloat) -> WindowAction? { .pointed(from: start, to: CGPoint(x: 100 + x, y: 100 + y), reach: 20) }
        #expect(at(5, 5) == nil)
        #expect(at(60, 3) == .rightHalf && at(-60, 3) == .leftHalf && at(-60, -3) == .leftHalf)
        #expect(at(0, -60) == .topHalf && at(0, 60) == .bottomHalf)
        #expect(at(40, 40) == .bottomRight && at(-40, 40) == .bottomLeft && at(-40, -40) == .topLeft && at(40, -40) == .topRight)
    }

    @Test func anotherDisplayGetsTheSamePlace() {
        let old = CGRect(x: 0, y: 0, width: 1000, height: 1000), new = CGRect(x: 1000, y: -500, width: 2000, height: 500)
        #expect(WindowPlace.moved(CGRect(x: 500, y: 0, width: 500, height: 1000), from: old, to: new) == CGRect(x: 2000, y: -500, width: 1000, height: 500))
        #expect(new.contains(WindowPlace.moved(CGRect(x: -300, y: 900, width: 1400, height: 400), from: old, to: new)))
    }

    @Test func aWindowTooWideForItsHalfStaysOnTheDisplay() {
        #expect(WindowPlace.inside(CGRect(x: 0, y: 0, width: 1000, height: 800), origin: CGPoint(x: 500, y: 0), size: CGSize(width: 700, height: 800)) == CGPoint(x: 300, y: 0))
    }

    @Test func aDisplayAboveTheFirstHasNegativeHeights() {
        #expect(WindowPlace.flipped(CGRect(x: 0, y: 982, width: 1920, height: 1080), firstDisplayHeight: 982) == CGRect(x: 0, y: -1080, width: 1920, height: 1080))
    }
}
