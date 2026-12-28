import Metal

/// The memory the graphics chip reads its moments from: a sheet for each picture that can be under
/// way, and one more, used in turn, so that nothing is written over while the chip still reads it.
struct PuppetSheets {
    private let device: MTLDevice
    private var sheets: [MTLBuffer]
    private var turn = 0

    /// - Parameter corners: how many of them a sheet has room for at first. It grows when a moment has more.
    init(on device: MTLDevice, corners: Int) throws {
        self.device = device
        let room = corners * PuppetDrawList.floatsPerVertex * MemoryLayout<Float>.stride
        sheets = try (0..<3).map { _ -> MTLBuffer in
            guard let sheet = device.makeBuffer(length: room, options: .storageModeShared) else { throw PuppetKit.Failure.noMetal }
            return sheet
        }
    }

    /// Writes a moment on the next sheet: its corners, and after them the triangles of what is folded.
    /// - Returns: nil when there is nothing to write, or no memory for it.
    mutating func write(_ moment: PuppetMoment) -> PuppetSheet? {
        let corners = moment.vertices.count * MemoryLayout<Float>.stride
        let folded = moment.folded.count * MemoryLayout<UInt16>.stride
        guard corners > 0 else { return nil }
        turn = (turn + 1) % sheets.count
        if sheets[turn].length < corners + folded {
            guard let larger = device.makeBuffer(length: (corners + folded) * 3 / 2, options: .storageModeShared) else { return nil }
            sheets[turn] = larger
        }
        let memory = sheets[turn]
        moment.vertices.withUnsafeBytes { memory.contents().copyMemory(from: $0.baseAddress!, byteCount: corners) }
        if folded > 0 {
            moment.folded.withUnsafeBytes { (memory.contents() + corners).copyMemory(from: $0.baseAddress!, byteCount: folded) }
        }
        return PuppetSheet(memory: memory, folded: corners)
    }
}

/// One moment as the graphics chip reads it.
struct PuppetSheet {
    /// It begins with the corners.
    let memory: MTLBuffer
    /// Where in it the triangles of what is folded begin.
    let folded: Int

    /// Draws one item of it, with the brush and the picture as they are set.
    /// - Parameter list: the kit's own list of triangles (`PuppetKit.list`).
    func draw(_ draw: PuppetDraw, list: MTLBuffer, with brush: MTLRenderCommandEncoder) {
        brush.drawIndexedPrimitives(type: .triangle, indexCount: draw.indexCount, indexType: .uint16,
                                    indexBuffer: draw.isFolded ? memory : list,
                                    indexBufferOffset: (draw.isFolded ? folded : 0) + draw.indexStart * MemoryLayout<UInt16>.stride,
                                    instanceCount: 1, baseVertex: draw.baseVertex, baseInstance: 0)
    }
}
