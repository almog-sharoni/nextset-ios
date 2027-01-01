import BodyKit
import Foundation
import Metal
import MotionKit
import os
import simd
import UIKit

/// Who moves the points of the skin.
enum BodySkin: String, Sendable {
    /// The compute step on the graphics chip.
    case gpu
    /// BodyKit on the processor; the points are copied.
    case cpu
}

/// One body in one look on the graphics chip: its file as it is, the triangles and the pictures of the look. Made once and used
/// for every exercise; nothing in it changes.
final class BodyOutfit: @unchecked Sendable {
    let engine: BodyEngine
    let dress: any BodyDress
    let file: any MTLBuffer
    let index: (buffer: any MTLBuffer, offset: Int, count: Int, type: MTLIndexType)
    let pictures: [any MTLTexture]

    /// Reads and unpacks files: some tenths of a second, away from the main thread.
    init(_ engine: BodyEngine, _ person: BodyMesh.Kind) throws {
        self.engine = engine
        let dress = try engine.look.dress(person), body = dress.body
        self.dress = dress
        file = try engine.buffer(body.data, "body file")
        if let own = dress.triangles {
            index = (try engine.buffer(own, "triangles of the look"), 0, own.count, .uint32)
        } else {
            index = (file, body.ranges[.triangle]!.lowerBound, body.triangleCount * 3, .uint16)
        }
        // The unpacked bytes go when the textures are there.
        pictures = try dress.pictures().map(engine.texture)
    }
}

/// One body in one exercise on the graphics chip: the moved points, and room for the numbers of the
/// pictures that are on their way.
///
/// Only one thread encodes pictures of a figure at a time: the main thread for a view, one task for a still picture. What
/// other threads touch (``shared``) is behind a lock.
final class Body3DFigure: @unchecked Sendable {
    static let onTheirWay = 3

    let outfit: BodyOutfit
    let scene: BodyScene
    let skin: BodySkin
    var engine: BodyEngine { outfit.engine }

    private let work, corners, gearIndex, shape, bent, pulled, face: any MTLBuffer
    private let gearCount: Int
    private let tables: [any MTLBuffer]
    private let growIndex, growDirection: (any MTLBuffer)?
    private let setUp: [BodyPass], withBar: [BodyPass], withoutBar: [BodyPass]
    private var rooms: [Room] = []
    /// What the threads of Metal change, too.
    private struct Shared: Sendable {
        /// Rooms that no picture on its way uses.
        var free: [Int]
        /// The rest pose is on the graphics chip. Not before the chip has made it: iOS refuses work of an app that is leaving the
        /// screen, and a body without its rest pose would stay invisible.
        var isSetUp = false
    }
    private let shared: OSAllocatedUnfairLock<Shared>
    private var poser: BodyPoser
    /// Not asked for yet, or what the look said.
    private var crop: AnatomyCrop??
    private var fits: (key: SIMD3<Double>, fits: BodyFraming.Fits)?

    /// The buffers of one picture on its way.
    private struct Room: @unchecked Sendable {
        let position, normal, numbers, gear: any MTLBuffer
    }
    private static let numbersLength = 16 * 1024

    /// Takes some hundredths of a second: call it away from the main thread.
    init(_ outfit: BodyOutfit, _ movement: Movement, skin: BodySkin = .gpu) throws {
        let engine = outfit.engine, scene = BodyScene(movement, look: engine.look, dress: outfit.dress), body = scene.body
        self.outfit = outfit; self.scene = scene; self.skin = skin
        work = try engine.buffer(body.work(main: scene.movement.primary, helping: scene.movement.secondary, sides: scene.movement.sides), "working muscles")
        corners = try engine.buffer(scene.gear.vertices, "equipment")
        gearIndex = try engine.buffer(scene.gear.triangles, "equipment triangles")
        gearCount = scene.gear.triangles.count
        let point = MemoryLayout<SIMD4<Float>>.stride
        shape = try engine.buffer(body.vertexCount * point, "shape", onChipOnly: true)
        bent = try engine.buffer(body.vertexCount * point, "bent", onChipOnly: true)
        pulled = try engine.buffer(body.pulledCount * point, "pulled", onChipOnly: true)
        face = try engine.buffer(body.triangleCount * point, "faces", onChipOnly: true)
        let own = scene.dress.tables(in: movement)
        guard own.count <= 4 else { throw Body3DError("a look may bring 4 tables") }
        tables = try own.enumerated().map { try engine.buffer($1, "table \($0) of the look") }
        let growth = scene.stage.growth
        guard growth.allSatisfy({ $0.points.count == $0.directions.count && $0.points.allSatisfy { Int($0) < body.vertexCount } }) else { throw Body3DError("a growth list of the look is wrong") }
        growIndex = growth.isEmpty ? nil : try engine.buffer(growth.flatMap(\.points), "growth")
        growDirection = growth.isEmpty ? nil : try engine.buffer(growth.flatMap { $0.directions.map { SIMD4($0, 0) } }, "growth directions")
        setUp = body.setUpPasses
        withBar = body.passes(bar: true, growth: growth.map(\.points.count))
        withoutBar = body.passes(bar: false, growth: growth.map(\.points.count))
        poser = scene.stage.poser
        shared = OSAllocatedUnfairLock(initialState: Shared(free: Array(0..<Self.onTheirWay)))
        for i in 0..<Self.onTheirWay {
            rooms.append(Room(position: try engine.buffer(body.vertexCount * point, "points \(i)"), normal: try engine.buffer(body.vertexCount * point, "normals \(i)"),
                              numbers: try engine.buffer(Self.numbersLength, "numbers \(i)"), gear: try engine.buffer(max(scene.gear.partCount, 1) * 64, "equipment places \(i)")))
        }
    }

    /// The camera of an angle; computed again only when something of it changes.
    private func fitted(_ picture: Body3DPicture, aspect: Double) -> BodyFraming.Fits? {
        if picture.shot != nil { return nil }
        let key = SIMD3(picture.yaw, picture.pitch, aspect)
        if let fits, fits.key == key { return fits.fits }
        let new = scene.fits(picture, aspect: aspect)
        fits = (key, new)
        return new
    }

    /// The crop of a small picture, `nil` if the look has none. The first call takes some milliseconds.
    func close(points: Double, yaw: Double, pitch: Double) -> BodyFraming.Shot? {
        if crop == nil { crop = .some(scene.dress.crop(in: scene.movement)) }
        return crop??.still(scene.movement, points: points, yaw: yaw, pitch: pitch)
    }

    /// How many pictures are on their way.
    var waiting: Int { Self.onTheirWay - shared.withLock { $0.free.count } }

    /// Writes the numbers of one picture, each block where the constant address space may start (256 in the simulator).
    private struct Numbers {
        let buffer: any MTLBuffer
        var end = 0
        mutating func put<T: BitwiseCopyable>(_ list: [T]) throws -> Int {
            let length = list.count * MemoryLayout<T>.stride, at = end
            guard at + max(length, 16) <= buffer.length else { throw Body3DError("too many numbers for one picture") }
            list.withUnsafeBytes { if let from = $0.baseAddress { (buffer.contents() + at).copyMemory(from: from, byteCount: length) } }
            end = (at + max(length, 16) + 255) / 256 * 256
            return at
        }
    }

    /// The points and normals of a picture, for the tests. The picture must be finished.
    struct Points { let positions, normals: [SIMD4<Float>] }

    /// Draws one picture into `target` and commits it. Returns `false` without doing anything when three pictures are still on
    /// their way.
    /// - Parameters:
    ///   - target: `nil` moves the points only.
    ///   - present: The drawable of a view.
    ///   - finished: Called on a thread of Metal: seconds on the graphics chip, or the error.
    @discardableResult
    func draw(
        _ picture: Body3DPicture, into target: (texture: any MTLTexture, targets: BodyTargets)?, present: (any MTLDrawable)? = nil,
        finished: @escaping @Sendable (Result<Double, any Error>, Points?) -> Void
    ) throws -> Bool {
        guard let (number, isSetUp) = shared.withLock({ now in now.free.popLast().map { ($0, now.isSetUp) } }) else { return false }
        var handedOver = false
        defer { if !handedOver { shared.withLock { $0.free.append(number) } } }
        let room = rooms[number], body = scene.body, file = outfit.file
        let moment = scene.moment(picture)
        guard let commands = engine.queue.makeCommandBuffer() else { throw Body3DError("no command buffer") }
        commands.label = "body"

        var numbers = Numbers(buffer: room.numbers)
        let places = GearMesh.parts(moment.equipment)
        places.withUnsafeBytes { if let from = $0.baseAddress { room.gear.contents().copyMemory(from: from, byteCount: min($0.count, room.gear.length)) } }

        if skin == .cpu {
            scene.stage.move(&poser, to: moment)
            for (points, to) in [(poser.positions, room.position), (poser.normals, room.normal)] {
                points.withUnsafeBytes { to.contents().copyMemory(from: $0.baseAddress!, byteCount: min($0.count, to.length)) }
            }
        } else {
            let matrices = try numbers.put(moment.body.matrices), shapes = try numbers.put(moment.body.shapes)
            let swelling = try numbers.put(moment.body.swelling + moment.growth)
            let settings = try numbers.put([moment.body.press, moment.body.flat(unitsPerMetre: body.scale)])
            guard let e = commands.makeComputeCommandEncoder() else { throw Body3DError("no compute step") }
            e.label = "skin"
            for (section, slot) in BodyShaders.Slot.sections { e.setBuffer(file, offset: body.ranges[section]!.lowerBound, index: slot) }
            e.setBuffer(shape, offset: 0, index: BodyShaders.Slot.shape)
            e.setBuffer(bent, offset: 0, index: BodyShaders.Slot.bent)
            e.setBuffer(room.position, offset: 0, index: BodyShaders.Slot.position)
            e.setBuffer(room.normal, offset: 0, index: BodyShaders.Slot.normal)
            e.setBuffer(pulled, offset: 0, index: BodyShaders.Slot.pulled)
            e.setBuffer(face, offset: 0, index: BodyShaders.Slot.faceNormal)
            e.setBuffer(room.numbers, offset: matrices, index: BodyShaders.Slot.matrices)
            e.setBuffer(room.numbers, offset: shapes, index: BodyShaders.Slot.shapes)
            e.setBuffer(room.numbers, offset: swelling, index: BodyShaders.Slot.swelling)
            e.setBuffer(room.numbers, offset: settings, index: BodyShaders.Slot.settings)
            if let growIndex, let growDirection {
                e.setBuffer(growIndex, offset: 0, index: BodyShaders.Slot.growIndex)
                e.setBuffer(growDirection, offset: 0, index: BodyShaders.Slot.growDirection)
            }
            // The flat hands belong to the exercise: the rest pose is made once, again until a picture with it is finished.
            for pass in (isSetUp ? [] : setUp) + (moment.body.bar == nil ? withoutBar : withBar) where pass.count > 0 {
                let pipeline = engine.kernels[pass.kernel]!
                e.setComputePipelineState(pipeline)
                var n = pass.numbers
                e.setBytes(&n, length: n.count * 4, index: BodyShaders.Slot.pass)
                // Whole groups, the kernels skip what is too much: the simulator knows no other way.
                let group = min(pipeline.maxTotalThreadsPerThreadgroup, 64)
                e.dispatchThreadgroups(MTLSize(width: (pass.count + group - 1) / group, height: 1, depth: 1), threadsPerThreadgroup: MTLSize(width: group, height: 1, depth: 1))
            }
            e.endEncoding()
        }

        if let target {
            let aspect = Double(target.targets.width) / Double(target.targets.height)
            let studio = scene.studio(picture, moment: moment, aspect: aspect, fits: fitted(picture, aspect: aspect))
            let light = try numbers.put(studio.numbers), rows = try numbers.put(scene.numbers(picture))
            try drawShadow(commands, target.targets, room, studio: light, rows: rows)
            try drawPicture(commands, target, room, picture, studio: light, rows: rows, floor: studio.hasFloor)
        }

        if let present { commands.present(present) }
        let shared = shared, wanted = target == nil, count = body.vertexCount, moved = skin == .gpu
        commands.addCompletedHandler { @Sendable done in
            let result: Result<Double, any Error> = done.error.map { .failure($0) } ?? .success(done.gpuEndTime - done.gpuStartTime)
            finished(result, wanted ? Points(positions: Self.read(room.position, count), normals: Self.read(room.normal, count)) : nil)
            let isMade = moved && done.error == nil
            shared.withLock { now in
                now.free.append(number)
                if isMade { now.isSetUp = true }
            }
        }
        handedOver = true
        commands.commit()
        return true
    }

    private static func read(_ buffer: any MTLBuffer, _ count: Int) -> [SIMD4<Float>] {
        Array(UnsafeBufferPointer(start: buffer.contents().bindMemory(to: SIMD4<Float>.self, capacity: count), count: count))
    }

    private func bindBody(_ e: any MTLRenderCommandEncoder, _ room: Room, rows: Int) {
        e.setVertexBuffer(room.position, offset: 0, index: 1)
        e.setVertexBuffer(room.normal, offset: 0, index: 2)
        e.setVertexBuffer(outfit.file, offset: scene.body.ranges[.zone]!.lowerBound, index: 3)
        e.setVertexBuffer(work, offset: 0, index: 4)
        for (i, table) in tables.enumerated() {
            e.setVertexBuffer(table, offset: 0, index: 5 + i)
            e.setFragmentBuffer(table, offset: 0, index: 5 + i)
        }
        e.setVertexBuffer(room.numbers, offset: rows, index: 9)
        e.setFragmentBuffer(room.numbers, offset: rows, index: 9)
        let index = outfit.index
        e.drawIndexedPrimitives(type: .triangle, indexCount: index.count, indexType: index.type, indexBuffer: index.buffer, indexBufferOffset: index.offset)
    }
    private func bindGear(_ e: any MTLRenderCommandEncoder, _ room: Room) {
        guard gearCount > 0 else { return }
        e.setVertexBuffer(corners, offset: 0, index: 1)
        e.setVertexBuffer(room.gear, offset: 0, index: 2)
        e.drawIndexedPrimitives(type: .triangle, indexCount: gearCount, indexType: .uint32, indexBuffer: gearIndex, indexBufferOffset: 0)
    }

    private func drawShadow(_ commands: any MTLCommandBuffer, _ targets: BodyTargets, _ room: Room, studio: Int, rows: Int) throws {
        let pass = MTLRenderPassDescriptor()
        pass.depthAttachment.texture = targets.shadow
        pass.depthAttachment.loadAction = .clear; pass.depthAttachment.storeAction = .store; pass.depthAttachment.clearDepth = 1
        guard let e = commands.makeRenderCommandEncoder(descriptor: pass) else { throw Body3DError("no shadow") }
        e.label = "shadow"
        e.setDepthStencilState(engine.writesDepth)
        e.setVertexBuffer(room.numbers, offset: studio, index: 0)
        e.setFragmentBuffer(room.numbers, offset: studio, index: 0)
        e.setRenderPipelineState(engine.bodyShadow)
        bindBody(e, room, rows: rows)
        e.setRenderPipelineState(engine.gearShadow)
        bindGear(e, room)
        e.endEncoding()
    }

    private func drawPicture(_ commands: any MTLCommandBuffer, _ target: (texture: any MTLTexture, targets: BodyTargets), _ room: Room, _ picture: Body3DPicture,
                             studio: Int, rows: Int, floor: Bool) throws {
        let pass = MTLRenderPassDescriptor()
        let c = pass.colorAttachments[0]!
        c.texture = target.targets.colour; c.resolveTexture = target.texture
        c.loadAction = .clear; c.storeAction = .multisampleResolve
        c.clearColor = picture.page.map { MTLClearColor(red: Double($0 >> 16 & 0xFF) / 255, green: Double($0 >> 8 & 0xFF) / 255, blue: Double($0 & 0xFF) / 255, alpha: 1) }
            ?? MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        pass.depthAttachment.texture = target.targets.depth
        pass.depthAttachment.loadAction = .clear; pass.depthAttachment.storeAction = .dontCare; pass.depthAttachment.clearDepth = 1
        guard let e = commands.makeRenderCommandEncoder(descriptor: pass) else { throw Body3DError("no picture") }
        e.label = "picture"
        e.setVertexBuffer(room.numbers, offset: studio, index: 0)
        e.setFragmentBuffer(room.numbers, offset: studio, index: 0)
        e.setFragmentTexture(target.targets.shadow, index: 0)
        for (i, texture) in outfit.pictures.enumerated() { e.setFragmentTexture(texture, index: 1 + i) }
        e.setDepthStencilState(engine.writesDepth)
        e.setFrontFacing(.counterClockwise)
        e.setCullMode(.back)
        e.setRenderPipelineState(engine.body)
        bindBody(e, room, rows: rows)
        e.setRenderPipelineState(engine.gear)
        bindGear(e, room)
        if floor {
            e.setCullMode(.none)
            e.setDepthStencilState(engine.testsDepth)
            e.setRenderPipelineState(engine.floor)
            e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        }
        e.endEncoding()
    }
}

/// Makes engines and figures away from the main thread and keeps what is used again: the compiled shaders of a look, and
/// the body that was read last with its pictures.
actor BodyWorkshop {
    static let shared = BodyWorkshop()

    private var engines: [String: Task<BodyEngine, any Error>] = [:]
    private var last: BodyOutfit?

    func engine(_ look: any BodyLook) async throws -> BodyEngine {
        if let made = engines[look.name] { return try await made.value }
        let task = Task.detached(priority: .userInitiated) { try BodyEngine(look) }
        engines[look.name] = task
        do { return try await task.value } catch { engines[look.name] = nil; throw error }
    }

    /// iOS needs memory: about 28 MB of pictures are read again when the next body is shown.
    func forget() { last = nil }
    private var listens = false
    private func listen() {
        guard !listens else { return }
        listens = true
        Task {
            let warning = await MainActor.run { UIApplication.didReceiveMemoryWarningNotification }
            NotificationCenter.default.addObserver(forName: warning, object: nil, queue: nil) { _ in Task { await BodyWorkshop.shared.forget() } }
        }
    }

    private func outfit(_ engine: BodyEngine, _ person: BodyMesh.Kind) throws -> BodyOutfit {
        if let last, last.engine === engine, last.dress.body.kind == person { return last }
        last = nil
        let new = try BodyOutfit(engine, person)
        last = new
        return new
    }

    func figure(_ movement: Movement, _ person: BodyMesh.Kind, look: any BodyLook = AnatomyLook(), skin: BodySkin = .gpu) async throws -> Body3DFigure {
        let state = Body3DLog.signposter.beginInterval("load")
        defer { Body3DLog.signposter.endInterval("load", state) }
        listen()
        let engine = try await engine(look)
        // Somebody who taps through the exercises wants the last one only.
        try Task.checkCancellation()
        return try Body3DFigure(outfit(engine, person), movement, skin: skin)
    }
}
