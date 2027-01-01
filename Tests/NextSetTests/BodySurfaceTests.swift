import BodyKit
import Metal
import MotionKit
import SwiftUI
import Testing
import UIKit
@testable import NextSet

extension Body3DTests {
    /// The view that draws the 3D body, in a real window: when it draws, when it stops, and what it gives back. Inside ``Body3DTests`` because
    /// these share the workshop: one after the other.
    @Suite("3D body in a window")
    @MainActor
    struct InAWindow {
        /// A window over the app with one body in it.
        @MainActor
        private final class Place {
            let window: UIWindow, screen = UIViewController(), surface: BodySurface
            var state: BodySurfaceState

            init(_ figure: Body3DFigure, runs: Bool = true) throws {
                let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
                window = UIWindow(windowScene: scene)
                state = BodySurfaceState(runs: runs, place: runs ? nil : 0.5, home: BodyCamera(yaw: 30, pitch: 8), touch: .none, colours: VisualColors(), reduceMotion: false, isShown: true, measures: false)
                surface = BodySurface(figure, state)
                surface.frame = CGRect(x: 20, y: 200, width: 300, height: 300)
                screen.view.addSubview(surface)
                window.rootViewController = screen
                window.isHidden = false
            }
            func change(_ edit: (inout BodySurfaceState) -> Void) {
                edit(&state)
                surface.apply(state)
            }
            func close() {
                window.isHidden = true
                window.rootViewController = nil
            }
            /// Pictures drawn in a time.
            func pictures(in seconds: Double) async throws -> Int {
                let before = surface.drawn
                try await Task.sleep(for: .seconds(seconds))
                return surface.drawn - before
            }
            /// Waits until something is so, at most 10 seconds: the Mac of CI is busy.
            func wait(until isSo: () -> Bool) async throws -> Bool {
                for _ in 0..<200 {
                    if isSo() { return true }
                    try await Task.sleep(for: .milliseconds(50))
                }
                return isSo()
            }
        }

        private func figure(_ id: String = "barbell-back-squat", _ person: BodyMesh.Kind = .man) async throws -> Body3DFigure {
            try await BodyWorkshop.shared.figure(#require(Movement.withID(id)), person)
        }

        /// In the background and on another screen nothing is drawn and the moment stays; back in front it goes on from there.
        @Test func stopsWhenItIsNotShown() async throws {
            let place = try Place(await figure())
            defer { place.close() }
            let moves = try await place.wait { place.surface.drawn > 5 }
            #expect(moves, "it moves")
            #expect(place.surface.hasTargets)
            place.change { $0.isShown = false }
            #expect(place.surface.isPaused && !place.surface.hasTargets)
            let moment: Double = place.surface.life.progress
            #expect(try await place.pictures(in: 0.6) == 0, "hidden")
            #expect(place.surface.life.progress == moment)
            let before = place.surface.drawn
            place.change { $0.isShown = true }
            let back = try await place.wait { place.surface.drawn > before + 3 }
            #expect(back, "it goes on")
            place.surface.removeFromSuperview()
            #expect(place.surface.isPaused)
            #expect(try await place.pictures(in: 0.4) == 0, "not in a window")
        }

        /// A sheet over all of it stops it, a low one does not, and it goes on when the sheet has gone.
        @Test func waitsBehindASheet() async throws {
            let place = try Place(await figure())
            defer { place.close() }
            let moves = try await place.wait { place.surface.drawn > 5 }
            #expect(moves)

            let low = UIViewController()
            low.modalPresentationStyle = .pageSheet
            low.sheetPresentationController?.detents = [.custom { _ in 120 }]
            place.screen.present(low, animated: false)
            try await Task.sleep(for: .milliseconds(300))
            let free = place.surface.drawn
            let goesOn = try await place.wait { place.surface.drawn > free + 3 }
            #expect(goesOn, "a low sheet leaves the body free")
            #expect(!place.surface.isCovered)
            place.screen.dismiss(animated: false)
            let isGone = try await place.wait { place.screen.presentedViewController == nil }
            #expect(isGone)

            let sheet = UIViewController()
            sheet.modalPresentationStyle = .pageSheet
            place.screen.present(sheet, animated: false)
            let covered = try await place.wait { place.surface.isCovered }
            #expect(covered, "behind the sheet")
            let moment: Double = place.surface.life.progress
            #expect(try await place.pictures(in: 0.8) == 0)
            #expect(place.surface.preferredFramesPerSecond <= 5)
            #expect(place.surface.life.progress == moment)
            place.screen.dismiss(animated: false)
            let before = place.surface.drawn
            let back = try await place.wait { place.surface.drawn > before + 3 }
            #expect(back && !place.surface.isCovered, "it goes on")
        }

        /// Another size, light and dark, colours and the page in the middle of a repetition: it goes on, and a still body is drawn again.
        @Test func changesInTheMiddleOfARepetition() async throws {
            let place = try Place(await figure("db-biceps-curl", .woman))
            defer { place.close() }
            let sizes: [CGSize] = [CGSize(width: 160, height: 330), CGSize(width: 54, height: 54), CGSize(width: 0, height: 0), CGSize(width: 340, height: 240)]
            for (number, size) in sizes.enumerated() {
                place.surface.frame.size = size
                place.change {
                    $0.colours = VisualColors(dark: number % 2 == 0, workout: number % 2 == 0 ? .blue : .yellow)
                    $0.page = number % 2 == 0 ? 0x0B0D11 : nil
                }
                let before = place.surface.drawn, moment: Double = place.surface.life.progress
                if size.width > 0 {
                    let goesOn = try await place.wait { place.surface.drawn > before + 3 }
                    #expect(goesOn, "\(size)")
                } else {
                    try await Task.sleep(for: .milliseconds(200))
                }
                #expect(abs(place.surface.life.progress - moment) < 0.9 && place.surface.life.progress.isFinite)
            }
            place.change { $0.runs = false }
            try await Task.sleep(for: .milliseconds(300))
            var before = place.surface.drawn
            #expect(try await place.pictures(in: 0.4) == 0, "it stands still and costs nothing")
            for change in [{ (s: inout BodySurfaceState) in s.colours = VisualColors(dark: false, workout: .green) }, { (s: inout BodySurfaceState) in s.touch = .free }] {
                before = place.surface.drawn
                place.change(change)
                let again = try await place.wait { place.surface.drawn > before }
                #expect(again, "one picture for the change")
            }
        }

        /// The body that was shown before is let go with its 28 MB of pictures, and the view with its memory.
        @Test func theOtherBodyIsLetGo() async throws {
            weak var oldOutfit: BodyOutfit?, oldSurface: BodySurface?
            do {
                let man = try await figure("barbell-back-squat", .man)
                oldOutfit = man.outfit
                let place = try Place(man)
                oldSurface = place.surface
                _ = try await place.wait { place.surface.drawn > 3 }
                place.surface.removeFromSuperview()
                place.close()
            }
            let woman = try await figure("barbell-back-squat", .woman)
            #expect(woman.outfit.dress.body.kind == .woman)
            for _ in 0..<100 where oldOutfit != nil || oldSurface != nil { try await Task.sleep(for: .milliseconds(50)) }
            #expect(oldSurface == nil, "the view is gone")
            #expect(oldOutfit == nil, "the man and his pictures are gone")
            // The same body for another exercise is not read again.
            let next = try await figure("leg-press", .woman)
            #expect(next.outfit === woman.outfit)
            await BodyWorkshop.shared.forget()
            let after = try await figure("leg-press", .woman)
            #expect(after.outfit !== woman.outfit, "after a memory warning it is read again")
        }

        /// Scrolled out of its list it stops, and goes on when it is seen again. One picture is there from the start.
        @Test func waitsOutsideOfAList() async throws {
            let place = try Place(await figure())
            defer { place.close() }
            let list = UIScrollView(frame: CGRect(x: 0, y: 100, width: 390, height: 400))
            list.contentSize = CGSize(width: 390, height: 3000)
            place.surface.frame = CGRect(x: 20, y: 1000, width: 300, height: 300)
            list.addSubview(place.surface)
            place.screen.view.addSubview(list)
            let waits = try await place.wait { place.surface.isCovered }
            #expect(waits && place.surface.drawn >= 1)
            #expect(try await place.pictures(in: 0.8) == 0)
            list.contentOffset.y = 900
            let before = place.surface.drawn
            let back = try await place.wait { place.surface.drawn > before + 3 }
            #expect(back && !place.surface.isCovered)
        }

        /// A view that is made again goes on at the angle the user had turned it to.
        @Test func keepsTheAngle() async throws {
            var state = BodySurfaceState(runs: false, place: 0.3, home: BodyCamera(yaw: 30, pitch: 8), touch: .none, colours: VisualColors(), reduceMotion: false, isShown: false, measures: false)
            let figure = try await figure()
            #expect(BodySurface(figure, state).camera.yaw == 30)
            state.wish = BodyCamera(yaw: 120, pitch: 8)
            #expect(BodySurface(figure, state).camera.yaw == 120)
        }

        /// Who taps through the exercises gets the last one; what nobody waits for any more is not made.
        @Test func whatNobodyWaitsForIsNotMade() async throws {
            let movement = try #require(Movement.withID("leg-press"))
            let task = Task { try await BodyWorkshop.shared.figure(movement, .man) }
            task.cancel()
            await #expect(throws: CancellationError.self) { try await task.value }
        }
    }
}
