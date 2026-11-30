import AppKit
import XCTest
@testable import Atlantis

final class WorldCollectionTests: XCTestCase {
    /// A world saved before it was named used to crash launch: NSMenuItem
    /// asserts on the nil title while the World menu is built.
    @MainActor
    func testWorldMenuTitlesUnnamedWorld() throws {
        let collection = try XCTUnwrap(WorldCollection())
        let named = RDAtlantisWorldPreferences()
        named.setPreference("Named World" as NSString, forKey: "atlantis.world.name", withCharacter: nil)
        collection.addWorld(named)
        collection.addWorld(RDAtlantisWorldPreferences())

        let menu = try XCTUnwrap(collection.worldMenu())
        let titles = menu.items.filter { $0.representedObject is RDAtlantisWorldPreferences }.map(\.title)

        XCTAssertEqual(Set(titles), ["Named World", "Untitled World"])
    }
}
