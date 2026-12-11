# Screenshot and pixel tests

`Tests/ScreenshotTests` draws the real views into bitmaps and reads the pixels
back. Those assertions are the fragile part of the suite: the runner's colour
management and compositing differ from a developer's machine, so an expected RGB
tuple is a claim about the machine rather than about the code.

- **Absolute RGB is for pixels the test drew itself.** When one code path draws
  both the view and the bitmap, comparing a pixel with the colour the code was
  asked for is sound — that is what `assertPixels` in
  `CaptureAppearanceSnapshotTests` does.
- **Across a boundary, compare two renders.** When an `NSImage`, cursor image or
  colour profile crosses into the bitmap, render the same code twice with one
  input changed (same shape, two tints) and assert that the pixels differ where
  that input shows, and that each render leans its own way.
  `testDiagonalResizeCursorDrawsItsHaloTint` is the worked example: it counts
  differing pixels, then checks the warm render leans red and the cool one blue.
- **Keep the mutation alive.** The comparison has to go red when the input is
  dropped, for example when both renders use the same tint; otherwise it proves
  nothing and reads as green.
- **When the environment cannot answer, skip with the reason.** `XCTSkip` naming
  the limit keeps the tolerance where it is, and keeps the gap visible;
  `PANELUMI_LIVE_CAPTURE_TESTS=1` gates the tests that need real screen pixels.
