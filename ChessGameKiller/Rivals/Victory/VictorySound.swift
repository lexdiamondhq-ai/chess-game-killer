import AVFoundation

/// What a victory scene sounds like, made here from what the app already has: Beatrice's voice
/// on top; under her the next rival's own theme, slowed, lowered and sunk in a hall's echo,
/// darker and louder on each road (the King's theme under the throne); and wind and thunder
/// made from noise, by code. The Lionheart's road ends on the checkmate horn, the throne on
/// the cathedral bell.
final class VictorySound {
    private let story: VictoryStory
    private let engine = AVAudioEngine()
    private let theme = AVAudioPlayerNode()
    private let voice = AVAudioPlayerNode()
    private let sting = AVAudioPlayerNode()
    private let pitch = AVAudioUnitTimePitch()
    private let shade = AVAudioUnitEQ(numberOfBands: 1)
    private let hall = AVAudioUnitReverb()
    private let air = VictoryAir()
    private var airNode: AVAudioSourceNode?

    private var voiceFile: AVAudioFile?
    private var stingFile: AVAudioFile?
    private var running = false
    private var voiceStarted = false
    private var stung = false
    /// The weather's beats already thundered.
    private var rumbled = Set<Int>()

    init(story: VictoryStory) {
        self.story = story
    }

    /// When the one sound that must stand out comes, in seconds into her voice: the horn as
    /// "The Ashen King is awake", the bell as "This... is the Beauty of Chess". Nil on the other
    /// roads, which end on the theme alone.
    private var stingAt: Double? {
        switch story.weather {
        case .torchesDie, .dawn: return story.nameAt
        default: return nil
        }
    }

    /// 0 (the Apprentice's road) to 1 (up to the throne): darker, slower, wetter, louder.
    private var dread: Float { Float(min(story.step, 4)) / 4 }

    /// Starts the music and the wind. Nothing is heard if the files are missing (the scene still
    /// plays, in silence), as in a test host.
    func start() {
        guard !running else { return }
        let music = story.next.map { RivalFilm.of($0).themeURL } ?? RivalFilm.of(.grandmaster).themeURL
        guard let musicURL = music, let themeFile = try? AVAudioFile(forReading: musicURL) else { return }
        voiceFile = story.voiceURL.flatMap { try? AVAudioFile(forReading: $0) }
        let stingName = story.weather == .dawn ? "win" : "checkmate-horn"
        if stingAt != nil, let url = Bundle.main.url(forResource: stingName, withExtension: "mp3") {
            stingFile = try? AVAudioFile(forReading: url)
        }

        let finale = story.weather == .dawn
        // Slower and lower with every rival: at the Lionheart's road the King's court plays at
        // three quarters speed, a fifth down. The throne lifts it back toward the light.
        pitch.rate = finale ? 0.92 : 0.9 - 0.14 * dread
        pitch.pitch = finale ? -100 : -200 - 300 * dread
        let band = shade.bands[0]
        band.filterType = .lowPass
        band.frequency = finale ? 7000 : 2400 - 1400 * dread
        band.bypass = false
        hall.loadFactoryPreset(finale ? .cathedral : .largeHall2)
        hall.wetDryMix = finale ? 45 : 32 + 30 * dread

        let source = AVAudioSourceNode { [air] _, _, frames, buffers in
            air.render(frames: Int(frames), into: UnsafeMutableAudioBufferListPointer(buffers))
            return noErr
        }
        airNode = source
        let mono = AVAudioFormat(standardFormatWithSampleRate: VictoryAir.rate, channels: 1)

        [theme, pitch, shade, hall, voice, sting, source].forEach { engine.attach($0) }
        engine.connect(theme, to: pitch, format: themeFile.processingFormat)
        engine.connect(pitch, to: shade, format: themeFile.processingFormat)
        engine.connect(shade, to: hall, format: themeFile.processingFormat)
        engine.connect(hall, to: engine.mainMixerNode, format: themeFile.processingFormat)
        if let voiceFile { engine.connect(voice, to: engine.mainMixerNode, format: voiceFile.processingFormat) }
        if let stingFile { engine.connect(sting, to: hall, format: stingFile.processingFormat) }
        engine.connect(source, to: engine.mainMixerNode, format: mono)

        theme.volume = 0
        sting.volume = 0.9
        voice.volume = 1
        air.bed = bedLevel
        engine.prepare()
        do { try engine.start() } catch { return }
        theme.scheduleFile(themeFile, at: nil)
        theme.play()
        running = true
    }

    /// The wind under everything: a breath in the Apprentice's stones, a gale in the storm.
    private var bedLevel: Float {
        switch story.weather {
        case .embers: return 0.05
        case .leaves: return 0.09
        case .storm: return 0.16
        case .torchesLight: return 0.1
        case .torchesDie: return 0.11
        case .dawn: return 0.04
        }
    }

    /// Keeps the sound with the picture, `time` seconds into the scene.
    func follow(_ time: Double) {
        guard running else { return }
        let spoken = time - VictoryStory.voiceDelay
        if !voiceStarted, spoken >= 0, let voiceFile {
            voiceStarted = true
            voice.scheduleFile(voiceFile, at: nil)
            voice.play()
        }
        theme.volume = themeLevel(at: time)
        if let stingAt, !stung, spoken >= stingAt - 0.05, let stingFile {
            stung = true
            sting.scheduleFile(stingFile, at: nil)
            sting.play()
        }
        for (index, beat) in thunder.enumerated() where !rumbled.contains(index) && spoken >= beat.at {
            rumbled.insert(index)
            air.strike(beat.strength)
        }
        // The storm's wind dies as the Berserker's thunder goes quiet; the throne's settles.
        switch story.weather {
        case .torchesLight: air.bed = spoken < 11 ? bedLevel : bedLevel * 0.45
        case .dawn: air.bed = spoken < story.revealAt ? bedLevel : bedLevel * 0.3
        default: break
        }
    }

    /// Thunder, in seconds into her voice, and how hard it strikes (0 to 1).
    private var thunder: [(at: Double, strength: Float)] {
        switch story.weather {
        case .storm: return story.beats.map { ($0 + 0.35, 0.8) }
        case .torchesLight: return [(story.beats.first ?? 2, 0.5)]
        case .torchesDie: return [(story.nameAt, 1)]
        case .dawn: return [(story.crackAt, 0.35)]
        default: return []
        }
    }

    /// The theme fades in under her first words, sits beneath her voice, swells when the next
    /// rival's name is carved, and fades with the last picture.
    private func themeLevel(at time: Double) -> Float {
        let under: Float = 0.3 + 0.2 * dread
        let rise = Float(min(1, time / 3.5))
        let swellStart = VictoryStory.voiceDelay + story.nameAt
        let swell = Float(max(0, min(1, (time - swellStart) / 2)))
        let out = Float(max(0, min(1, (story.length - time) / 1.4)))
        return (under * rise + (0.85 - under) * swell) * out
    }

    func pause() {
        guard running else { return }
        engine.pause()
    }

    func resume() {
        guard running, !engine.isRunning else { return }
        try? engine.start()
    }

    func stop() {
        guard running else { return }
        running = false
        [theme, voice, sting].forEach { $0.stop() }
        engine.stop()
    }
}

/// Wind and thunder from noise, filled on the sound's own thread. The scene only says how
/// strong the wind is (`bed`) and when thunder strikes; the rest happens sample by sample.
final class VictoryAir {
    static let rate: Double = 44_100

    /// How loud the wind is, 0 to about 0.2.
    var bed: Float = 0
    private var strikeQueued: Float = 0
    private var rumble: Float = 0
    private var wind: Float = 0
    private var low: Float = 0
    private var lower: Float = 0
    private var gust: Float = 0
    private var phase: Float = 0
    private var seed: UInt32 = 0x9E37_79B9

    func strike(_ strength: Float) {
        strikeQueued = max(strikeQueued, strength)
    }

    private func noise() -> Float {
        seed ^= seed << 13
        seed ^= seed >> 17
        seed ^= seed << 5
        return Float(seed) / Float(UInt32.max) * 2 - 1
    }

    func render(frames: Int, into buffers: UnsafeMutableAudioBufferListPointer) {
        if strikeQueued > 0 {
            rumble = max(rumble, strikeQueued)
            strikeQueued = 0
        }
        let decay: Float = 0.99997
        let target = bed
        for frame in 0..<frames {
            let white = noise()
            // Two gentle low passes: a soft roar for the wind, a deep one for the thunder.
            low += (white - low) * 0.02
            lower += (low - lower) * 0.01
            phase += 0.000_004
            if phase > 1 { phase -= 1 }
            gust += ((0.6 + 0.4 * sin(phase * 2 * .pi)) - gust) * 0.000_05
            wind += (target - wind) * 0.000_05
            let sample = low * wind * gust * 5 + (lower * 6 + low * 2) * rumble
            rumble *= decay
            for buffer in buffers {
                buffer.mData?.assumingMemoryBound(to: Float.self)[frame] = max(-1, min(1, sample))
            }
        }
    }
}
