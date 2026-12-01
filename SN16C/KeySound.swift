// -----------------------------------------------------------------------------
// Copyright © 2026 GigaRip LLC.
//
// Licensed under the MIT License or the Apache License, Version 2.0, at your
// option. See LICENSE-MIT and LICENSE-APACHE in the repository root.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// -----------------------------------------------------------------------------

import AVFoundation

/// The key click. The sound is synthesised here rather than shipped as a
/// recording: a short burst of noise for the snap, over a quick low thud.
///
/// An audio output that is not running has to start before it can play, and how long that
/// takes depends on the hardware: about 40 ms for a MacBook's speakers, half a second for
/// some displays and audio interfaces. A click that late is worse than none, so it is left
/// out. The output is running by then, and stays running while keys are being pressed, so
/// the clicks that follow are on time.
final class KeySound {
    static let shared = KeySound()
    private static let defaultsKey = "keyClick"

    /// A click is left out if the output takes longer than this to start.
    private static let latestStart: TimeInterval = 0.1
    /// The output is let go this long after the last key press.
    private static let lingerAfterKey: TimeInterval = 10

    private let engine = AVAudioEngine()
    private var nodes: [AVAudioPlayerNode] = []
    private var next = 0
    private var buffer: AVAudioPCMBuffer?
    private var release: DispatchWorkItem?

    /// The engine is only touched on this queue, so a key press never waits for the sound.
    private let queue = DispatchQueue(label: "com.gigarip.sn16c.keysound", qos: .userInteractive)

    private init() {
        UserDefaults.standard.register(defaults: [Self.defaultsKey: true])
        queue.async { [self] in prepare() }
    }

    private func prepare() {
        let samples = Self.clickSamples()
        guard let format = AVAudioFormat(standardFormatWithSampleRate: Self.sampleRate, channels: 1),
            let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)),
            let channel = buffer.floatChannelData?[0]
        else { return }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        for (index, sample) in samples.enumerated() { channel[index] = Float(sample) / 32_768 }
        self.buffer = buffer

        // A few players in rotation, so fast typing doesn't cut a click short.
        nodes = (0..<4).map { _ in
            let node = AVAudioPlayerNode()
            engine.attach(node)
            engine.connect(node, to: engine.mainMixerNode, format: format)
            node.volume = 0.6
            return node
        }
    }

    var isEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: Self.defaultsKey) }
        set { UserDefaults.standard.set(newValue, forKey: Self.defaultsKey) }
    }

    /// Plays the click, unless the audio output is too slow to start for it to be on time.
    /// `played` is told which happened.
    func play(then played: ((Bool) -> Void)? = nil) {
        guard isEnabled else { return }
        let pressed = Date()
        queue.async { [self] in
            guard let buffer, !nodes.isEmpty else { return }
            if !engine.isRunning {
                guard (try? engine.start()) != nil else { return }
                nodes.forEach { $0.play() }
            }
            // Measured from the key press, so a key pressed while the output was still
            // starting is left out as well.
            let onTime = Date().timeIntervalSince(pressed) <= Self.latestStart
            if onTime {
                let node = nodes[next]
                next = (next + 1) % nodes.count
                node.scheduleBuffer(buffer, at: nil, options: .interrupts)
            }
            played?(onTime)

            release?.cancel()
            let item = DispatchWorkItem { [self] in engine.stop() }
            release = item
            queue.asyncAfter(deadline: .now() + Self.lingerAfterKey, execute: item)
        }
    }

    static let sampleRate = 44_100.0

    /// The click as 40 ms of mono 16-bit samples.
    static func clickSamples() -> [Int16] {
        let count = Int(sampleRate * 0.040)

        var seed: UInt64 = 0x16C
        func noise() -> Double {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Double(seed >> 33) / Double(1 << 30) - 1
        }

        var samples = [Int16]()
        samples.reserveCapacity(count)
        var previous = 0.0
        for index in 0..<count {
            let t = Double(index) / sampleRate
            // Differencing the noise takes out its low end, leaving a crisp tick.
            let raw = noise()
            let snap = (raw - previous) * 0.5 * exp(-t / 0.0022)
            previous = raw
            let thud = sin(2 * .pi * 950 * t) * 0.45 * exp(-t / 0.007)
            let value = max(-1, min(1, snap * 0.8 + thud))
            samples.append(Int16(value * 26_000))
        }
        return samples
    }

    /// The click as a WAV file.
    static func clickWAV() -> Data {
        let samples = clickSamples()
        func bytes<T: FixedWidthInteger>(_ value: T) -> Data {
            withUnsafeBytes(of: value.littleEndian) { Data($0) }
        }
        let dataSize = UInt32(samples.count * 2)
        var wav = Data("RIFF".utf8) + bytes(36 + dataSize) + Data("WAVEfmt ".utf8)
        wav += bytes(UInt32(16)) + bytes(UInt16(1)) + bytes(UInt16(1))
        wav += bytes(UInt32(sampleRate)) + bytes(UInt32(sampleRate) * 2) + bytes(UInt16(2)) + bytes(UInt16(16))
        wav += Data("data".utf8) + bytes(dataSize)
        for sample in samples { wav += bytes(sample) }
        return wav
    }
}
