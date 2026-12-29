# LiftData

The SwiftData layer of NextSet: `@Model` classes, `ModelContainerFactory`, record mapping and stores
(docs/ARCHITECTURE.md section 4). It depends on `LiftCore` and on nothing else.

SwiftData exists only on Apple platforms, so this package **cannot be compiled in the Linux container**.
It is compiled and tested in CI on macOS as part of the Xcode project (`project.yml`); its tests live in
`Tests/NextSetTests`, which is hosted by the app. Syntax-check it on Linux with `scripts/parse-check.sh`.

Current state: a placeholder (`SchemaProbe`) and a first `ModelContainerFactory` that prove that the SwiftData
macros compile and that a container can be created in CI. The real models replace the placeholder.
