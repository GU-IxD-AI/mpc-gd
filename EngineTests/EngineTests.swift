import CoreData
import SpriteKit
import XCTest
@testable import MPCGD

final class SavedGameReaderTests: XCTestCase {
    func testIncompleteRowsDoNotHideValidGameOrChangeTheStore() throws {
        let app = try XCTUnwrap(UIApplication.shared.delegate as? AppDelegate)
        let coordinator = NSPersistentStoreCoordinator(managedObjectModel: app.managedObjectModel)
        try coordinator.addPersistentStore(ofType: NSInMemoryStoreType, configurationName: nil, at: nil)
        let context = NSManagedObjectContext(concurrencyType: .mainQueueConcurrencyType)
        context.persistentStoreCoordinator = coordinator
        let originalContext = app.managedObjectContext
        app.managedObjectContext = context
        defer { app.managedObjectContext = originalContext }

        let genome = MPCGDGenome()
        genome.numLives = 7
        let payload = GameHandler.convertGenomeToParameters(genome, gameID: "Valid", userID: "Test").getJsonRepresentation()
        func insert(id: String?, pack: String?, parameters: String?) {
            let row = NSEntityDescription.insertNewObject(forEntityName: GAMEDBTOKEN, into: context)
            row.setValue(id, forKey: "gameID")
            row.setValue(pack, forKey: "gamePackID")
            row.setValue(parameters, forKey: "gameParameters")
            row.setValue(true, forKey: "isLocked")
        }
        insert(id: nil, pack: "Pack", parameters: payload)
        insert(id: "No pack", pack: nil, parameters: payload)
        insert(id: "No parameters", pack: "Pack", parameters: nil)
        insert(id: "Valid", pack: "Pack", parameters: payload)
        try context.save()
        context.reset()

        XCTAssertEqual(GameHandler.retrieveGameNames().map { $0.0 }, ["Valid"])
        XCTAssertEqual(GameHandler.retrieveGamePack("Pack"), ["Valid"])
        XCTAssertNil(GameHandler.retrieveGame("No parameters", packID: "Pack").0)
        let (loaded, locked) = GameHandler.retrieveGame("Valid", packID: "Pack")
        XCTAssertEqual(loaded?.numLives, 7)
        XCTAssertTrue(locked)
        XCTAssertFalse(context.hasChanges)
        XCTAssertEqual(try context.count(for: NSFetchRequest<NSManagedObject>(entityName: GAMEDBTOKEN)), 4)
    }
}

final class SceneLifecycleTests: XCTestCase {
    func testStoryboardConnectsGameToApplicationScene() throws {
        let windowScene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let delegate = try XCTUnwrap(windowScene.delegate as? GameSceneDelegate)
        XCTAssertTrue(delegate.window?.windowScene === windowScene)
        let controller = try XCTUnwrap(delegate.window?.rootViewController as? GameViewController)
        let gameScene = try XCTUnwrap((controller.view as? SKView)?.scene as? MainScene)
        XCTAssertTrue((UIApplication.shared.delegate as? AppDelegate)?.getMainScene() === gameScene)
        XCTAssertEqual(Bundle.main.object(forInfoDictionaryKey: "MinimumOSVersion") as? String, "18.0")
    }

    func testInterruptedGameResumes() throws {
        try checkInterruption(initiallyPaused: false)
    }

    func testManuallyPausedGameStaysPaused() throws {
        try checkInterruption(initiallyPaused: true)
    }

    private func checkInterruption(initiallyPaused: Bool) throws {
        let windowScene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let delegate = try XCTUnwrap(windowScene.delegate as? GameSceneDelegate)
        let scene = try XCTUnwrap((UIApplication.shared.delegate as? AppDelegate)?.getMainScene())
        let game = try XCTUnwrap(scene.fascinator)
        let view = try XCTUnwrap(scene.view)
        let wasPaused = game.isPaused
        let viewWasPaused = view.isPaused
        let neededResume = game.needsUnpausingAfterFocusLost
        defer {
            if wasPaused { game.pauseImmediately() } else { game.releaseFromPause() }
            game.needsUnpausingAfterFocusLost = neededResume
            view.isPaused = viewWasPaused
        }

        if initiallyPaused { game.pauseImmediately() } else { game.releaseFromPause() }
        game.needsUnpausingAfterFocusLost = false
        delegate.sceneWillResignActive(windowScene)
        XCTAssertTrue(game.isPaused)
        XCTAssertTrue(view.isPaused)
        delegate.sceneDidEnterBackground(windowScene)
        XCTAssertEqual(game.needsUnpausingAfterFocusLost, !initiallyPaused)
        delegate.sceneWillEnterForeground(windowScene)
        delegate.sceneDidBecomeActive(windowScene)
        XCTAssertEqual(game.isPaused, initiallyPaused)
        XCTAssertFalse(game.needsUnpausingAfterFocusLost)
        XCTAssertFalse(view.isPaused)
    }
}
