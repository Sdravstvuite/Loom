@testable import LoomUI
import XCTest

final class GlassBackendPolicyTests: XCTestCase {
    func testRequestResolutionAndAbsolutePath() {
        let invalid = LoomGlassBackendPolicy(environment: ["TG_LOOM_GLASS_BACKEND": "other", "LOOM_GPUI_BUNDLE": "./a"])
        XCTAssertFalse(invalid.isRequestedByEnvironment)
        XCTAssertEqual(invalid.requested, .metal)
        XCTAssertNil(invalid.bundlePath)
        var policy = LoomGlassBackendPolicy(environment: ["TG_LOOM_GLASS_BACKEND": "gpui", "LOOM_GPUI_BUNDLE": "/a"])
        XCTAssertTrue(policy.isRequestedByEnvironment)
        XCTAssertEqual(policy.bundlePath, "/a")
        XCTAssertEqual(policy.active(hasGPUI: false), .metal)
        XCTAssertEqual(policy.active(hasGPUI: true), .gpui)
        XCTAssertFalse(policy.select(.gpui))
        XCTAssertTrue(policy.select(.metal))
        XCTAssertEqual(policy.active(hasGPUI: true), .metal)
    }

    func testMetalSkipsLookupAndGPUICachesMissesUntilReset() {
        let cache = LoomGlassRendererCache<Int>()
        var lookups = 0
        var warmed: [Int] = []
        func resolve(_ backend: LoomGlassBackend) -> Int? {
            cache.resolve(for: backend, find: {
                lookups += 1
                return lookups == 1 ? nil : lookups
            }, warm: { warmed.append($0) })
        }

        XCTAssertNil(resolve(.metal))
        XCTAssertEqual(lookups, 0)
        XCTAssertNil(resolve(.gpui))
        XCTAssertNil(resolve(.gpui))
        XCTAssertEqual(lookups, 1)
        XCTAssertTrue(warmed.isEmpty)

        cache.reset()
        XCTAssertEqual(resolve(.gpui), 2)
        XCTAssertEqual(resolve(.gpui), 2)
        XCTAssertNil(resolve(.metal))
        XCTAssertEqual(lookups, 2)
        XCTAssertEqual(warmed, [2])
        cache.reset()
        XCTAssertEqual(resolve(.gpui), 3)
        XCTAssertEqual(warmed, [2, 3])
    }

    func testResetReleasesTheRenderer() {
        final class Renderer {}
        let cache = LoomGlassRendererCache<Renderer>()
        weak var renderer: Renderer?
        _ = cache.resolve(for: .gpui, find: { Renderer() }, warm: { renderer = $0 })
        XCTAssertNotNil(renderer)
        cache.reset()
        XCTAssertNil(renderer)
    }

    func testRendererIsCachedBeforeWarmUp() {
        let cache = LoomGlassRendererCache<Int>()
        let renderer = cache.resolve(for: .gpui, find: { 7 }, warm: { value in
            let cached = cache.resolve(for: .gpui, find: {
                XCTFail("Repeated lookup during warm-up")
                return nil
            }, warm: { _ in XCTFail("Repeated warm-up") })
            XCTAssertEqual(cached, value)
        })
        XCTAssertEqual(renderer, 7)
    }

    func testReportsOnceButCountsEveryMiss() {
        var stats = LoomGlassDrawStats()
        stats.drew()
        XCTAssertTrue(stats.missed("texture"))
        XCTAssertFalse(stats.missed("texture"))
        XCTAssertTrue(stats.missed("buffer"))
        XCTAssertEqual(stats.draws, 1)
        XCTAssertEqual(stats.misses, 3)
    }
}
