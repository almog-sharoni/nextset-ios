# Decisions of body-metal (3D bodies drawn with Metal)

### D-730 The drawing layer is split at the border of Metal
**Question:** What lives in BodyKit and what in the app.
**Choice:** BodyKit has everything without a call of Metal: passes, equipment meshes, cameras, lamps, `BodyLook`, the text of the shader. `App/NextSet/DesignSystem/Body3D` has the calls of Metal and the view.
**Why:** The part where mistakes are likely is tested on Linux in minutes; the Mac only proves that Metal takes it.

### D-731 The body files are resources of BodyKit
**Question:** Where the app gets the bodies from, now that something draws them (D-701).
**Choice:** `Sources/BodyKit/Bodies`, 2.1 MB, used by app and tests alike. This replaces D-701.
**Why:** One copy. The app grows by about 1 MB of download although nothing shows a body yet; taking `BodyKit` out of `project.yml` undoes that.

### D-732 The skin is moved by the compute step; the processor can do it too
**Question:** `BodyPoser` is fast enough to start without compute.
**Choice:** The compute step is the normal way; `skin: .cpu` copies BodyPoser's points and draws the same picture.
**Why:** It was asked for, and the phone can now compare both (`-body3d "stats,skin=cpu"`).

### D-733 The shader is text that is compiled on the phone
**Question:** A `.metal` file or source text.
**Choice:** Swift strings, compiled once per start when the first body is shown, away from the main thread.
**Why:** A look brings its own text; a build needs no Metal toolchain; a mistake ends in the fallback; the same text runs on Linux. The price is a wait at the first body, measured by the signpost `load`. When the look is chosen it can move to a `.metal` file without other changes.

### D-734 One plain look, outside both candidates
**Question:** What the bodies look like until the owner has chosen.
**Choice:** `NeutralLook`: matt light grey, clothes, muscles in the colours of the workout. No relief, no face, no warmth.
**Why:** It must not anticipate the choice, and it shows mistakes of pose and light best.

### D-735 Colours are tokens, mixed at most
**Question:** The web page has its own greys.
**Choice:** `VisualColors.body3D` uses the tokens of the person, the machines and the workout; the body is skin mixed with four fifths of its shade. With `onDisc` a machine has the colours of the disc, as today's person. The Fresh Plates palette came in by merging main, without a change of the layer's shader.
**Why:** No view may hold a colour value.

### D-736 sRGB is encoded in the shader
**Question:** An `_srgb` target or encoding by hand.
**Choice:** By hand, `bgra8Unorm` tagged sRGB, premultiplied.
**Why:** A clear picture is mixed with the page by Core Animation in sRGB values, as everything else in the app; edges look the same as in the web page, and an unlit token comes out exactly.

### D-737 The body turns all the way round
**Question:** MotionKit limits the angle (`Movement.turn`) because flat figures look wrong from some sides.
**Choice:** No limit sideways. Tilting only with `.free`, -2 to 50 degrees.
**Why:** A real body is right from every side, and the web page that the owner is judging does it too. The first angle is MotionKit's.

### D-738 The first movement of a finger decides, and down is handed on
**Question:** How turning lives with lists, with the number dial and with "swipe down puts the workout aside".
**Choice:** One recogniser on the body's own view: sideways turns, down goes to `onSwipeDown` if the screen gave one, everything else is refused so that a list gets it.
**Why:** Two recognisers that guess at the same touch are the usual cause of lost swipes. The dial is never involved because its touches start on the block.

### D-739 Pictures a second
**Question:** What "less" means in Low Power Mode.
**Choice:** 20 moving and 30 turning instead of 30 and 60; the same when the phone is hot. Nothing is drawn while nothing changes.
**Why:** A repetition lasts several seconds; 20 is still smooth enough to read it.

### D-740 A picture is left out rather than waited for
**Question:** What happens when the graphics chip is behind.
**Choice:** At most three pictures on their way; a fourth is skipped, and the main thread never waits.
**Why:** A late picture is not seen; a blocked screen is.

### D-741 One hidden argument, and it works without UI testing
**Question:** Every debug argument needs `-uiTesting`, which replaces the user's data with samples.
**Choice:** `-body3d`, debug builds only, is the exception. A release build does not read it.
**Why:** The owner should try it in a real workout on a real phone.

### D-742 Limbs give soft shade as 16 rods
**Question:** Contact shade between body, floor and machine.
**Choice:** Every limb is a round rod; a point gets darker by the sky they hide. A shadow map gives the cast shadow.
**Why:** The same idea as on the web page, no second pass over the picture, and it cannot flicker.
