# Scene lifecycle regression tests

Select the **MPCGD** scheme in Xcode and run **Product → Test** on an iOS 18 simulator and an iOS 27 simulator. The tests run inside the storyboard-launched app. They check the built minimum OS, the game window and SpriteKit scene, and whether a foreground transition resumes only a game interrupted while running.

To exercise the same simulator build on both runtimes from the command line:

```sh
xcodebuild -project MPCGD.xcodeproj -scheme MPCGD \
  -destination 'generic/platform=iOS Simulator' build-for-testing
# Run once for each simulator UDID from `xcrun simctl list devices available`.
xcodebuild -project MPCGD.xcodeproj -scheme MPCGD \
  -destination "id=$SIMULATOR_UDID" -parallel-testing-enabled NO test-without-building
```

For an end-to-end check on a device, play a preset, switch to Settings, and return. Verify that play and sound continue. Repeat after pausing the game manually: it should remain paused until you resume it.
