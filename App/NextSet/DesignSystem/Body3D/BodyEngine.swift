import BodyKit
import Foundation
import Metal
import os
import simd

/// Why a 3D body cannot be drawn. The view then shows today's figure.
struct Body3DError: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}

/// Signposts for Instruments (subsystem NextSet, category Body3D): `load`, `picture` on the processor and, as an
/// event, the time a picture took on the graphics chip.
enum Body3DLog {
    static let signposter = OSSignposter(subsystem: "NextSet", category: "Body3D")
    static let log = Logger(subsystem: "NextSet", category: "Body3D")
}

/// Metal, and the compiled shaders of one look: made once, away from the main thread.
///
/// The shader is text that is compiled here, not a `.metal` file (D-733). Everything in it is immutable after `init`, and
/// Metal allows its use from any thread.
final class BodyEngine: @unchecked Sendable {
    static let colour: MTLPixelFormat = .bgra8Unorm
    static let depth: MTLPixelFormat = .depth32Float
    static let samples = 4
    static let shadowSide = 1024

    let device: any MTLDevice
    let queue: any MTLCommandQueue
    let look: any BodyLook
    let kernels: [BodyPass.Kernel: any MTLComputePipelineState]
    let body, gear, floor, bodyShadow, gearShadow: any MTLRenderPipelineState
    let writesDepth, testsDepth: any MTLDepthStencilState

    init(_ look: any BodyLook) throws {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else { throw Body3DError("no Metal here") }
        guard device.supportsTextureSampleCount(Self.samples) else { throw Body3DError("no smoothing with \(Self.samples) samples") }
        queue.label = "Body3D"
        self.device = device; self.queue = queue; self.look = look
        let options = MTLCompileOptions()
        options.languageVersion = .version3_0
        let library = try device.makeLibrary(source: BodyShaders.source(for: look), options: options)
        func function(_ name: String) throws -> any MTLFunction {
            guard let f = library.makeFunction(name: name) else { throw Body3DError("the shader has no \(name)") }
            return f
        }
        var kernels: [BodyPass.Kernel: any MTLComputePipelineState] = [:]
        for k in BodyPass.Kernel.allCases { kernels[k] = try device.makeComputePipelineState(function: function(k.rawValue)) }
        self.kernels = kernels

        func picture(_ vertex: String, _ fragment: String, blends: Bool = false) throws -> any MTLRenderPipelineState {
            let d = MTLRenderPipelineDescriptor()
            d.label = fragment
            d.vertexFunction = try function(vertex); d.fragmentFunction = try function(fragment)
            d.rasterSampleCount = Self.samples
            d.depthAttachmentPixelFormat = Self.depth
            let c = d.colorAttachments[0]!
            c.pixelFormat = Self.colour
            if blends {
                // The colour is already multiplied with its opacity, as Core Animation wants it.
                c.isBlendingEnabled = true
                c.sourceRGBBlendFactor = .one; c.sourceAlphaBlendFactor = .one
                c.destinationRGBBlendFactor = .oneMinusSourceAlpha; c.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            }
            return try device.makeRenderPipelineState(descriptor: d)
        }
        func shadow(_ vertex: String) throws -> any MTLRenderPipelineState {
            let d = MTLRenderPipelineDescriptor()
            d.label = vertex
            d.vertexFunction = try function(vertex)
            d.depthAttachmentPixelFormat = Self.depth
            return try device.makeRenderPipelineState(descriptor: d)
        }
        body = try picture(look.vertex, look.fragment)
        gear = try picture("gearVertex", "gearFragment")
        floor = try picture("floorVertex", "floorFragment", blends: true)
        bodyShadow = try shadow(look.shadow)
        gearShadow = try shadow("gearShadow")

        func depthState(writes: Bool) throws -> any MTLDepthStencilState {
            let d = MTLDepthStencilDescriptor()
            d.depthCompareFunction = .less; d.isDepthWriteEnabled = writes
            guard let state = device.makeDepthStencilState(descriptor: d) else { throw Body3DError("no depth test") }
            return state
        }
        writesDepth = try depthState(writes: true)
        testsDepth = try depthState(writes: false)
    }

    func buffer(_ length: Int, _ label: String, onChipOnly: Bool = false) throws -> any MTLBuffer {
        guard let b = device.makeBuffer(length: max(length, 16), options: onChipOnly ? .storageModePrivate : .storageModeShared) else { throw Body3DError("no memory for \(label)") }
        b.label = label
        return b
    }
    func buffer<T: BitwiseCopyable>(_ list: [T], _ label: String) throws -> any MTLBuffer {
        let b = try buffer(list.count * MemoryLayout<T>.stride, label)
        list.withUnsafeBytes { if let from = $0.baseAddress { b.contents().copyMemory(from: from, byteCount: $0.count) } }
        return b
    }
    func buffer(_ bytes: Data, _ label: String) throws -> any MTLBuffer {
        let b = try buffer(bytes.count, label)
        bytes.withUnsafeBytes { if let from = $0.baseAddress { b.contents().copyMemory(from: from, byteCount: $0.count) } }
        return b
    }

    /// The pictures a look brings. Their bytes are numbers: no colour space touches them.
    func texture(_ picture: BodyLookPicture) throws -> any MTLTexture {
        let bytesPerPixel = picture.format == .grey ? 1 : 4
        guard picture.width > 0, picture.height > 0, picture.bytes.count == picture.width * picture.height * bytesPerPixel else { throw Body3DError("a picture of the look has a wrong size") }
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: picture.format == .grey ? .r8Unorm : .rgba8Unorm, width: picture.width, height: picture.height, mipmapped: picture.smaller)
        d.usage = .shaderRead
        d.storageMode = .shared
        guard let t = device.makeTexture(descriptor: d) else { throw Body3DError("no memory for a picture of the look") }
        picture.bytes.withUnsafeBytes {
            t.replace(region: MTLRegionMake2D(0, 0, picture.width, picture.height), mipmapLevel: 0, withBytes: $0.baseAddress!, bytesPerRow: picture.width * bytesPerPixel)
        }
        if picture.smaller, t.mipmapLevelCount > 1 {
            guard let commands = queue.makeCommandBuffer(), let blit = commands.makeBlitCommandEncoder() else { throw Body3DError("no step for the smaller copies") }
            blit.generateMipmaps(for: t)
            blit.endEncoding()
            commands.commit()
            // Some milliseconds, away from the main thread. iOS refuses this while the app leaves the screen, and the body is kept for
            // all exercises: without its smaller copies it would stay black.
            commands.waitUntilCompleted()
            if let error = commands.error { throw error }
        }
        return t
    }
}

/// What a picture is drawn into, as large as the view.
final class BodyTargets: @unchecked Sendable {
    let colour, depth, shadow: any MTLTexture
    let width, height: Int

    /// - Parameter old: The ones of another size; the shadow has always the same and is taken over.
    init(_ engine: BodyEngine, width: Int, height: Int, after old: BodyTargets? = nil) throws {
        self.width = width; self.height = height
        // Colour and depth are needed only inside a tile: on a phone they take no memory at all. The simulator cannot do that.
        #if targetEnvironment(simulator)
        let passing = MTLStorageMode.private
        #else
        let passing = MTLStorageMode.memoryless
        #endif
        func make(_ format: MTLPixelFormat, _ width: Int, _ height: Int, samples: Int, _ mode: MTLStorageMode, _ usage: MTLTextureUsage) throws -> any MTLTexture {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: width, height: height, mipmapped: false)
            if samples > 1 { d.textureType = .type2DMultisample; d.sampleCount = samples }
            d.storageMode = mode; d.usage = usage
            guard let t = engine.device.makeTexture(descriptor: d) else { throw Body3DError("no memory for a picture of \(width) x \(height)") }
            return t
        }
        colour = try make(BodyEngine.colour, width, height, samples: BodyEngine.samples, passing, .renderTarget)
        depth = try make(BodyEngine.depth, width, height, samples: BodyEngine.samples, passing, .renderTarget)
        if let old, old.shadow.device === engine.device { shadow = old.shadow; return }
        shadow = try make(BodyEngine.depth, BodyEngine.shadowSide, BodyEngine.shadowSide, samples: 1, .private, [.renderTarget, .shaderRead])
    }
}
