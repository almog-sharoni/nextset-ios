import BodyKit
import Foundation
import Metal
import MotionKit
import os
import simd

/// What one picture shows.
struct Body3DPicture: Sendable {
    /// Place on the path of the repetition, 0...1.
    var progress: Double
    /// Where the camera of a squat is, 0...1: the place on the path, eased.
    var deep: Double
    var yaw: Double
    var pitch: Double
    var zoom = 1.0
    var dark = false
    var colours: BodyColours
    /// 0xRRGGBB, or `nil` for a picture that lets the page shine through.
    var page: UInt32?
}

/// Who moves the points of the skin.
enum BodySkin: String, Sendable {
    /// The compute step on the graphics chip.
    case gpu
    /// BodyKit on the processor; the points are copied.
    case cpu
}

/// One body in one exercise on the graphics chip: its file as it is, the moved points, and room for the numbers of the
/// pictures that are on their way.
///
/// Only one thread encodes pictures of a figure at a time: the main thread for a view, one task for a still picture. What
/// other threads touch (``shared``) is behind a lock.
final class Body3DFigure: @unchecked Sendable {
    static let onTheirWay = 3

    let engine: BodyEngine
    let scene: BodyScene
    let skin: BodySkin

    private let parts: BodyLookParts
    private let file, work, corners, gearIndex, shape, bent, pulled, face: any MTLBuffer
    private let bodyIndex: (buffer: any MTLBuffer, offset: Int, count: Int, type: MTLIndexType)
    private let gearCount: Int
    private let tables: [any MTLBuffer]
    private let pictures: [any MTLTexture]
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
    private var fits: (key: SIMD3<Double>, fits: BodyFraming.Fits)?

    /// The buffers of one picture on its way.
    private struct Room: @unchecked Sendable {
        let position, normal, numbers, gear: any MTLBuffer
    }
    private static let numbersLength = 16 * 1024

    /// Takes some hundredths of a second: call it away from the main thread.
    init(_ engine: BodyEngine, scene: BodyScene, skin: BodySkin = .gpu) throws {
        self.engine = engine; self.scene = scene; self.skin = skin
        let body = scene.body
        parts = try engine.look.parts(for: body, in: scene.movement)
        file = try engine.buffer(body.data, "body file")
        work = try engine.buffer(body.work(main: scene.movement.primary, helping: scene.movement.secondary, sides: scene.movement.sides), "working muscles")
        corners = try engine.buffer(scene.gear.vertices, "equipment")
        gearIndex = try engine.buffer(scene.gear.triangles, "equipment triangles")
        gearCount = scene.gear.triangles.count
        let point = MemoryLayout<SIMD4<Float>>.stride
        shape = try engine.buffer(body.vertexCount * point, "shape", onChipOnly: true)
        bent = try engine.buffer(body.vertexCount * point, "bent", onChipOnly: true)
        pulled = try engine.buffer(body.pulledCount * point, "pulled", onChipOnly: true)
        face = try engine.buffer(body.triangleCount * point, "faces", onChipOnly: true)
        if let own = parts.triangles {
            bodyIndex = (try engine.buffer(own, "triangles of the look"), 0, own.count, .uint32)
        } else {
            bodyIndex = (file, body.ranges[.triangle]!.lowerBound, body.triangleCount * 3, .uint16)
        }
        guard parts.tables.count <= 4 else { throw Body3DError("a look may bring 4 tables") }
        tables = try parts.tables.enumerated().map { try engine.buffer($1, "table \($0) of the look") }
        pictures = try parts.pictures.map(engine.texture)
        let growth = parts.growth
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
        if skin == .cpu, !growth.isEmpty { throw Body3DError("the processor does not know the growth lists of a look") }
    }

    /// The camera of an angle; computed again only when something of it changes.
    private func fitted(_ picture: Body3DPicture, aspect: Double) -> BodyFraming.Fits {
        let key = SIMD3(picture.yaw, picture.pitch, aspect)
        if let fits, fits.key == key { return fits.fits }
        let new = scene.stage.framing.fits(yaw: picture.yaw, pitch: picture.pitch, fieldOfView: engine.look.fieldOfView, aspect: aspect)
        fits = (key, new)
        return new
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
        let room = rooms[number], body = scene.body
        var moment = scene.stage.moment(atProgress: picture.progress)
        let own = engine.look.moment(&moment.body, in: scene.movement, progress: picture.progress)
        guard own.growth.count == parts.growth.count * 2 else { throw Body3DError("the look gives \(own.growth.count) growth values for \(parts.growth.count) lists") }
        guard let commands = engine.queue.makeCommandBuffer() else { throw Body3DError("no command buffer") }
        commands.label = "body"

        var numbers = Numbers(buffer: room.numbers)
        let places = GearMesh.parts(moment.equipment)
        places.withUnsafeBytes { if let from = $0.baseAddress { room.gear.contents().copyMemory(from: from, byteCount: min($0.count, room.gear.length)) } }

        if skin == .cpu {
            poser.pose(moment.body)
            for (points, to) in [(poser.positions, room.position), (poser.normals, room.normal)] {
                points.withUnsafeBytes { to.contents().copyMemory(from: $0.baseAddress!, byteCount: min($0.count, to.length)) }
            }
        } else {
            let matrices = try numbers.put(moment.body.matrices), shapes = try numbers.put(moment.body.shapes)
            let swelling = try numbers.put(moment.body.swelling + own.growth)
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
            let aspect = Double(target.targets.width) / Double(target.targets.height), fov = engine.look.fieldOfView
            let eye = BodyEye(scene.stage.framing.shot(fitted(picture, aspect: aspect), deep: picture.deep, zoom: picture.zoom), yaw: picture.yaw, pitch: picture.pitch, fieldOfView: fov, aspect: aspect)
            let studio = scene.studio(eye: eye, yaw: picture.yaw, moment: moment, light: engine.look.light(dark: picture.dark), colours: picture.colours, floor: picture.pitch > 1)
            let light = try numbers.put(studio.numbers), rows = try numbers.put(own.numbers.isEmpty ? [.zero] : own.numbers)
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
        e.setVertexBuffer(file, offset: scene.body.ranges[.zone]!.lowerBound, index: 3)
        e.setVertexBuffer(work, offset: 0, index: 4)
        for (i, table) in tables.enumerated() {
            e.setVertexBuffer(table, offset: 0, index: 5 + i)
            e.setFragmentBuffer(table, offset: 0, index: 5 + i)
        }
        e.setVertexBuffer(room.numbers, offset: rows, index: 9)
        e.setFragmentBuffer(room.numbers, offset: rows, index: 9)
        e.drawIndexedPrimitives(type: .triangle, indexCount: bodyIndex.count, indexType: bodyIndex.type, indexBuffer: bodyIndex.buffer, indexBufferOffset: bodyIndex.offset)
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
        for (i, texture) in pictures.enumerated() { e.setFragmentTexture(texture, index: 1 + i) }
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
/// the body that was read last.
actor BodyWorkshop {
    static let shared = BodyWorkshop()

    private var engines: [String: Task<BodyEngine, any Error>] = [:]
    private var last: BodyMesh?

    func engine(_ look: any BodyLook) async throws -> BodyEngine {
        if let made = engines[look.name] { return try await made.value }
        let task = Task.detached(priority: .userInitiated) { try BodyEngine(look) }
        engines[look.name] = task
        do { return try await task.value } catch { engines[look.name] = nil; throw error }
    }

    private func mesh(_ person: BodyMesh.Kind) throws -> BodyMesh {
        if let last, last.kind == person { return last }
        let new = try BodyMesh(person)
        last = new
        return new
    }

    func figure(_ movement: Movement, _ person: BodyMesh.Kind, look: any BodyLook = NeutralLook(), skin: BodySkin = .gpu) async throws -> Body3DFigure {
        let state = Body3DLog.signposter.beginInterval("load")
        defer { Body3DLog.signposter.endInterval("load", state) }
        let engine = try await engine(look)
        // Somebody who taps through the exercises wants the last one only.
        try Task.checkCancellation()
        return try Body3DFigure(engine, scene: BodyScene(movement, body: mesh(person)), skin: skin)
    }
}
