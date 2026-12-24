import AVFoundation
import Darwin
import MachO
import UIKit

/// TEMPORARY, never merged: writes down what the films and the weather do, for the look at the real
/// screen. To /tmp/tour/probe.txt on the Mac, with the day's seconds in front.
@MainActor
enum FilmProbe {
    nonisolated private static let path = "/tmp/tour/probe.txt"
    nonisolated private static let desk = NSLock()

    nonisolated static func note(_ words: String) {
        desk.lock()
        defer { desk.unlock() }
        let now = Date().timeIntervalSince1970.truncatingRemainder(dividingBy: 86400)
        let line = String(format: "%.2f ", now) + words + "\n"
        guard let file = FileHandle(forWritingAtPath: path) else {
            try? line.write(toFile: path, atomically: false, encoding: .utf8)
            return
        }
        file.seekToEndOfFile()
        file.write(Data(line.utf8))
        try? file.close()
    }

    /// Says so when a call took longer than a quarter of a second.
    static func timed<T>(_ name: String, _ work: () -> T) -> T {
        let began = CACurrentMediaTime()
        let result = work()
        let took = CACurrentMediaTime() - began
        if took > 0.25 { note(String(format: "SLOW %@ took %.2f s", name, took)) }
        return result
    }

    private final class Pulse: @unchecked Sendable {
        private let lock = NSLock()
        private var answered = CACurrentMediaTime()
        func answer() { lock.lock(); answered = CACurrentMediaTime(); lock.unlock() }
        var last: CFTimeInterval { lock.lock(); defer { lock.unlock() }; return answered }
    }

    /// A thread of its own asks the main thread for an answer, four times a second. When none comes
    /// for a while, it reads for itself what the main thread is doing.
    nonisolated static func listen() {
        guard FileManager.default.fileExists(atPath: "/tmp/tour") else { return }
        let pid = ProcessInfo.processInfo.processIdentifier
        MainStack.learn()
        note("LAUNCH pid \(pid) \(ProcessInfo.processInfo.arguments.dropFirst().joined(separator: " "))")
        let thread = Thread {
            let pulse = Pulse()
            // Once with the main thread left running, so that nothing is done for the first time while it is held.
            _ = MainStack.words(MainStack.frames(hold: false))
            let marks: [Double] = [1.5, 4, 8, 14, 22, 32, 45, 60, 80]
            var asked = 0.0, said = 0, stalls = 0, looked = CACurrentMediaTime(), weighed = 0.0
            while true {
                Thread.sleep(forTimeInterval: 0.25)
                let now = CACurrentMediaTime()
                if now - looked > 1.5 { note(String(format: "HEART late by %.1f s", now - looked - 0.25)) }
                looked = now
                if now - weighed > 5 { weighed = now; note("MAC " + weight()) }
                if pulse.last >= asked {
                    if said > 0 { note(String(format: "AWAKE stall %d after %.1f s", stalls, pulse.last - asked)) }
                    said = 0
                    asked = now
                    DispatchQueue.main.async { pulse.answer() }
                    continue
                }
                if said < marks.count, now - asked > marks[said] {
                    if said == 0 { stalls += 1 }
                    said += 1
                    let frames = MainStack.frames(hold: true)
                    note(String(format: "STILL stall %d for %.1f s, ", stalls, now - asked) + weight())
                    for (k, line) in MainStack.words(frames).enumerated() { note("FRAME \(stalls).\(said) \(k) \(line)") }
                    looked = CACurrentMediaTime()
                }
            }
        }
        thread.name = "FilmProbe"
        thread.qualityOfService = .userInteractive
        thread.start()
    }

    /// How loaded the Mac is, and how heavy the app.
    nonisolated private static func weight() -> String {
        var load = [Double](repeating: 0, count: 3)
        getloadavg(&load, 3)
        var swap = [UInt64](repeating: 0, count: 4)
        var size = 32
        sysctlbyname("vm.swapusage", &swap, &size, nil, 0)
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        _ = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return String(format: "load %.0f swap %.0f MB app %.0f MB", load[0], Double(swap[2]) / 1_048_576, Double(info.phys_footprint) / 1_048_576)
    }

    static func state(_ player: AVPlayer, _ screen: AVPlayerLayer) -> String {
        let item = player.currentItem
        return "status \(item?.status.rawValue ?? -1) time \(String(format: "%.3f", item?.currentTime().seconds ?? -1)) rate \(player.rate)"
            + " control \(player.timeControlStatus.rawValue) \(player.reasonForWaitingToPlay?.rawValue ?? "-")"
            + " ready \(screen.isReadyForDisplay) opacity \(screen.opacity)"
            + (item?.error.map { " ERROR \($0)" } ?? "")
    }

    // The painter's pace, once a second.
    private static var ticks = 0, drawn = 0, lay = 0.0, layMost = 0.0, draw = 0.0, drawMost = 0.0, gap = 0.0, last = 0.0, said = 0.0
    static func tick() {
        let now = CACurrentMediaTime()
        if last > 0 { gap = max(gap, now - last) }
        last = now
        ticks += 1
    }
    static func drew(lay a: Double, draw b: Double) {
        drawn += 1; lay += a; layMost = max(layMost, a); draw += b; drawMost = max(drawMost, b)
    }
    static func pace(_ films: BroadcastWeather.Films, _ weather: BroadcastWeather) {
        let now = CACurrentMediaTime()
        guard now - said >= 1 else { return }
        let over = now - said
        said = now
        let shown = films.players.map { player in
            player.showing.map { "\($0.name)@\(Int($0.frame)):\(String(format: "%.2f", $0.share))" }.joined(separator: "+") + "(\(String(format: "%.2f", player.presence)))"
        }.joined(separator: " | ")
        note(String(format: "PACE %.0f ticks %.0f drawn a second, lay %.1f most %.1f ms, draw %.1f most %.1f ms, longest gap %.0f ms, ours %.2f %.2f gust %.2f ",
                    Double(ticks) / over, Double(drawn) / over, lay / Double(max(1, drawn)) * 1000, layMost * 1000,
                    draw / Double(max(1, drawn)) * 1000, drawMost * 1000, gap * 1000, weather.ours.left, weather.ours.right, weather.gust) + shown)
        ticks = 0; drawn = 0; lay = 0; layMost = 0; draw = 0; drawMost = 0; gap = 0
    }
}

/// TEMPORARY: what the main thread is doing, read from inside the app. The Mac's own `sample` took
/// minutes for one look on these overloaded Macs, and held the app still meanwhile.
enum MainStack {
    nonisolated(unsafe) private static var thread: thread_act_t = 0
    nonisolated(unsafe) private static var top: UInt = 0
    private static let room = 1 << 19
    nonisolated(unsafe) private static let copy = UnsafeMutableRawPointer.allocate(byteCount: 1 << 19, alignment: 16)
    nonisolated(unsafe) private static let state = UnsafeMutableRawPointer.allocate(byteCount: 272, alignment: 16)

    /// Called once, on the main thread.
    static func learn() {
        thread = mach_thread_self()
        top = UInt(bitPattern: pthread_get_stackaddr_np(pthread_self()))
        memset(copy, 0, room)
        memset(state, 0, 272)
    }

    /// The addresses the main thread is in, the innermost first. While it is held, only plain copies
    /// are made: anything that wants a lock the main thread has would wait for ever.
    static func frames(hold: Bool) -> [UInt] {
        #if arch(arm64)
        guard thread != 0 else { return [] }
        var count = mach_msg_type_number_t(68)
        let words = state.assumingMemoryBound(to: natural_t.self)
        if hold, thread_suspend(thread) != KERN_SUCCESS { return [] }
        let told = thread_get_state(thread, thread_state_flavor_t(6), words, &count)
        let sp = state.load(fromByteOffset: 248, as: UInt.self)
        var size = 0
        if told == KERN_SUCCESS, sp > 0, sp < top {
            size = Int(top - sp)
            if size > room { size = room }
            memcpy(copy, UnsafeRawPointer(bitPattern: sp), size)
        }
        if hold { thread_resume(thread) }
        guard size > 0 else { return [] }
        var found = [state.load(fromByteOffset: 256, as: UInt.self), state.load(fromByteOffset: 240, as: UInt.self)]
        var fp = state.load(fromByteOffset: 232, as: UInt.self)
        while found.count < 600, fp >= sp, fp + 16 <= sp + UInt(size), fp % 8 == 0 {
            let at = Int(fp - sp)
            let next = copy.load(fromByteOffset: at, as: UInt.self)
            found.append(copy.load(fromByteOffset: at + 8, as: UInt.self))
            guard next > fp else { break }
            fp = next
        }
        return found.map { $0 & 0x7fff_ffff_ffff }
        #else
        return []
        #endif
    }

    /// The innermost 45 by name, and after those only the app's own.
    static func words(_ frames: [UInt]) -> [String] {
        var lines: [String] = []
        for (k, address) in frames.enumerated() {
            var info = Dl_info()
            // A return address is one past its call.
            let at = k == 0 ? address : address &- 4
            guard at > 4096, dladdr(UnsafeRawPointer(bitPattern: at), &info) != 0 else {
                if k < 45 { lines.append("?") }
                continue
            }
            let library = info.dli_fname.map { (String(cString: $0) as NSString).lastPathComponent } ?? "?"
            guard k < 45 || library.hasPrefix("ChessGameKiller") else { continue }
            let name = info.dli_sname.map { String(cString: $0) } ?? "?"
            lines.append("\(k) \(library) \(name.prefix(150))")
        }
        return lines
    }
}
