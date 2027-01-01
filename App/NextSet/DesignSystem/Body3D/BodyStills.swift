import BodyKit
import CoreGraphics
import Metal
import MotionKit
import UIKit

/// Still pictures of the same scene, drawn off screen: for lists, and as PNG files for the widgets, which cannot draw with
/// Metal themselves.
enum BodyStills {
    /// What a picture is made of; a key for a cache.
    struct Request: Hashable, Sendable {
        var movementID: String
        var person: BodyMesh.Kind = .man
        /// Points, and pixels per point.
        var width = 200.0, height = 250.0
        var scale = 3.0
        /// Place on the path; the telling moment of the exercise (``TellingMoment``) when left out.
        var progress: Double?
        /// The angle; the one of the look for this exercise when left out.
        var yaw: Double?
        var colours = VisualColors(onDisc: false)
        /// 0xRRGGBB; transparent when left out.
        var page: UInt32?
    }

    /// Draws a picture. Takes some hundredths of a second, never on the main thread. Throws when Metal is not there: show
    /// `ThumbnailCache`'s picture then.
    /// Throws `CancellationError` when the task was cancelled: nobody waits for the picture, and nothing is wrong.
    @concurrent
    static func image(_ request: Request, look: any BodyLook = AnatomyLook()) async throws -> UIImage {
        guard let movement = Movement.withID(request.movementID) else { throw Body3DError("no movement \(request.movementID)") }
        let figure = try await BodyWorkshop.shared.figure(movement, request.person, look: look)
        let u = request.progress ?? TellingMoment.progress(of: movement), view = look.view(of: movement), yaw = request.yaw ?? view.yaw
        // A small picture comes close to the working muscle and leaves the finest lines out.
        let shot = request.width <= AnatomyCrop.widestPoints ? figure.close(points: request.width, yaw: yaw, pitch: view.pitch) : nil
        return try await image(figure, Body3DPicture(progress: u, deep: u, yaw: yaw, pitch: view.pitch, dark: request.colours.dark,
                                                   colours: request.colours.body3D, page: request.page, shot: shot, points: request.width),
                               width: Int((request.width * request.scale).rounded()), height: Int((request.height * request.scale).rounded()), scale: request.scale)
    }

    /// For a file that a widget reads. Only while the app is in front: in the background iOS refuses work on the graphics chip.
    @concurrent
    static func png(_ request: Request, look: any BodyLook = AnatomyLook()) async throws -> Data {
        guard let data = try await image(request, look: look).pngData() else { throw Body3DError("no PNG") }
        return data
    }

    /// Draws one picture of a figure that nobody else is drawing.
    @concurrent
    static func image(_ figure: Body3DFigure, _ picture: Body3DPicture, width: Int, height: Int, scale: Double = 1) async throws -> UIImage {
        guard (1...4096).contains(width), (1...4096).contains(height) else { throw Body3DError("a picture of \(width) x \(height)") }
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: BodyEngine.colour, width: width, height: height, mipmapped: false)
        d.usage = .renderTarget
        d.storageMode = .shared
        guard let texture = figure.engine.device.makeTexture(descriptor: d) else { throw Body3DError("no memory for the picture") }
        let targets = try BodyTargets(figure.engine, width: width, height: height)
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, any Error>) in
            do {
                let started = try figure.draw(picture, into: (texture, targets)) { result, _ in done.resume(with: result.map { _ in }) }
                if !started { done.resume(throwing: Body3DError("the figure is busy")) }
            } catch { done.resume(throwing: error) }
        }
        let row = width * 4
        var bytes = Data(count: row * height)
        bytes.withUnsafeMutableBytes { texture.getBytes($0.baseAddress!, bytesPerRow: row, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0) }
        let layout = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        guard let provider = CGDataProvider(data: bytes as CFData), let space = CGColorSpace(name: CGColorSpace.sRGB),
              let image = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: row, space: space, bitmapInfo: layout,
                                  provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        else { throw Body3DError("no picture from the bytes") }
        return UIImage(cgImage: image, scale: scale, orientation: .up)
    }
}

extension VisualColors {
    /// The colours of the 3D bodies: only tokens (docs/DESIGN.md 2.3), some of them mixed. ``AnatomyLook`` takes the working
    /// muscles from here and has tones of its own for everything else.
    var body3D: BodyColours {
        func value(_ pair: ColorPair) -> RGB { pair.value(mode) }
        typealias P = Neutrals.Person
        let skin = value(P.skin), shade = value(P.skinShade), machine = value(P.machine)
        // On a disc the machine has the colours of that disc.
        let light = RGB(rgb(.equipment)), dark = RGB(rgb(.equipmentShade))
        let cloth = value(P.cloth), weight = value(P.weight)
        // In the order of `GearMesh.kinds`: bar, plate, weight, pad, frame, cable, pulley, handle, stack.
        let gear = [dark, weight, weight, cloth, light, dark, light, cloth, dark]
        return BodyColours(
            body: skin.mixed(with: shade, 0.8).value, shade: machine.value, shorts: cloth.value, top: cloth.value, hair: value(Neutrals.Body.hair).value,
            sock: skin.value, shoe: skin.value, sole: machine.value, main: value(workout.musclePair).value, helping: value(workout.helperPair).value,
            // Yellow muscles are orange, or they would vanish on a light page; where the light falls they turn into the yellow of the plate.
            glow: workout == .yellow ? value(workout.platePair).value : nil, gear: gear.map(\.value)
        )
    }
}
