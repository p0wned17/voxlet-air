import AVFoundation
import os

/// One stream per recording. Ask for the model's format, but always check the
/// actual sample buffer: some devices keep their native rate and channel count.
final class SpeechAudio {
    private var converter: AVAudioConverter?

    static var settings: [String: Any] {
        [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: 16_000.0,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false,
        ]
    }

    func samples(from buffer: CMSampleBuffer) throws -> [Float] {
        let count = CMSampleBufferGetNumSamples(buffer)
        guard count > 0 else { return [] }
        guard let format = CMSampleBufferGetFormatDescription(buffer),
            var pcm = CMAudioFormatDescriptionGetStreamBasicDescription(format)?.pointee,
            pcm.mFormatID == kAudioFormatLinearPCM, pcm.mSampleRate > 0,
            pcm.mChannelsPerFrame > 0, let source = AVAudioFormat(streamDescription: &pcm),
            let input = AVAudioPCMBuffer(pcmFormat: source, frameCapacity: AVAudioFrameCount(count))
        else { throw VoiceError(L("The microphone returned an unsupported audio format.")) }
        input.frameLength = AVAudioFrameCount(count)
        let status = CMSampleBufferCopyPCMDataIntoAudioBufferList(
            buffer, at: 0, frameCount: Int32(count), into: input.mutableAudioBufferList
        )
        guard status == noErr else { throw VoiceError(L("Could not read the microphone audio.")) }
        return try convert(input)
    }

    func convert(_ input: AVAudioPCMBuffer) throws -> [Float] {
        let source = input.format
        var tail: [Float] = []
        if let converter, converter.inputFormat != source {
            tail = try finish()
        }
        if source.sampleRate == 16_000, source.channelCount == 1,
            source.commonFormat == .pcmFormatFloat32, let channel = input.floatChannelData?[0]
        {
            return tail + UnsafeBufferPointer(start: channel, count: Int(input.frameLength))
        }
        if converter == nil {
            guard let mono = AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1),
                let newConverter = AVAudioConverter(from: source, to: mono)
            else { throw VoiceError(L("Could not convert the audio format.")) }
            newConverter.downmix = source.channelCount > 1
            converter = newConverter
        }
        let frames = ceil(Double(input.frameLength) * 16_000 / source.sampleRate)
        return try tail + process(input, capacity: AVAudioFrameCount(frames) + 128)
    }

    func finish() throws -> [Float] {
        defer { converter = nil }
        return try process(nil, capacity: 1024)
    }

    private func process(_ input: AVAudioPCMBuffer?, capacity: AVAudioFrameCount) throws -> [Float] {
        guard let converter else { return [] }
        guard let output = AVAudioPCMBuffer(pcmFormat: converter.outputFormat, frameCapacity: capacity)
        else { throw VoiceError(L("Could not allocate an audio buffer.")) }
        // The converter may ask repeatedly. Return each input packet exactly once
        // and keep the resampling filter alive between callbacks.
        let supplied = OSAllocatedUnfairLock(initialState: false)
        var error: NSError?
        let result = converter.convert(to: output, error: &error) { _, status in
            guard let input else {
                status.pointee = .endOfStream
                return nil
            }
            let repeated = supplied.withLock { sent in
                defer { sent = true }
                return sent
            }
            status.pointee = repeated ? .noDataNow : .haveData
            return repeated ? nil : input
        }
        guard result != .error, let channel = output.floatChannelData?[0] else {
            throw error ?? VoiceError(L("Could not convert audio to 16 kHz."))
        }
        return Array(UnsafeBufferPointer(start: channel, count: Int(output.frameLength)))
    }

    static func level(_ samples: [Float]) -> Double {
        guard !samples.isEmpty else { return 0 }
        let power = samples.reduce(0) { $0 + $1 * $1 } / Float(samples.count)
        let decibels = 10 * log10(max(1e-8, Double(power)))
        return min(1, max(0, (decibels + 54) / 42))
    }
}
