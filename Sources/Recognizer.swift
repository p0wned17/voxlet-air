import Foundation

struct VoiceError: LocalizedError {
    let reason: String

    init(_ reason: String) {
        self.reason = reason
    }

    var errorDescription: String? { reason }
}

/// Keep previously committed sentences separate from tinyasr's revisable suffix.
struct Transcript {
    private struct Word: Decodable {
        let text: String
        let join: Bool?
    }

    private struct Event: Decodable {
        let type: String
        let words: [Word]?
        let open: [Word]?
        let tail: [Word]?
    }

    private(set) var committed = ""
    private var partial = ""
    var text: String { committed + partial }

    private static func append(_ words: [Word]?, to output: inout String, after prefix: String = "") {
        for word in words ?? [] where !word.text.isEmpty {
            let last = output.last ?? prefix.last
            if word.join != true, let last, !last.isWhitespace, word.text.first?.isWhitespace == false {
                output += " "
            }
            output += word.text
        }
    }

    mutating func apply(_ data: Data) throws {
        let events = try JSONDecoder().decode([Event].self, from: data)
        for event in events {
            switch event.type {
            case "commit", "replace":
                if event.type == "replace" { committed = "" }
                Self.append(event.words, to: &committed)
                partial = ""
            case "partial":
                partial = ""
                Self.append(event.open, to: &partial, after: committed)
                Self.append(event.tail, to: &partial, after: committed)
            default:
                // End-of-utterance events carry timing information, not text.
                break
            }
        }
    }
}

/// Owned by the serial speech queue. A session must never outlive its model.
final class Recognizer {
    private let model: OpaquePointer
    private var session: OpaquePointer?
    private var transcript = Transcript()

    init(modelsDirectory directory: URL) throws {
        var error = [CChar](repeating: 0, count: 512)
        guard let loaded = tinyasr_load_file(
            directory.appendingPathComponent("en-ru-uk.tzf").path,
            directory.appendingPathComponent("silero_vad.onnx").path,
            &error, 512
        ) else {
            throw VoiceError(L("Could not load tinyasr. ") + String(cString: error))
        }
        guard tinyasr_set_para_file(
            loaded, directory.appendingPathComponent("tinypar.tpar").path, &error, 512
        ) == 1 else {
            tinyasr_free(loaded)
            throw VoiceError(L("Could not load tinypar. ") + String(cString: error))
        }
        model = loaded
        var cores: UInt32 = 0
        var size = MemoryLayout.size(ofValue: cores)
        if sysctlbyname("hw.perflevel0.physicalcpu", &cores, &size, nil, 0) != 0 {
            cores = 2
        }
        tinyasr_set_threads(loaded, min(4, max(1, cores)))
    }

    deinit {
        cancel()
        tinyasr_free(model)
    }

    func start(language: String) throws {
        cancel()
        var error = [CChar](repeating: 0, count: 512)
        session = tinyasr_session_new(model, language, nil, 4, 0, &error, 512)
        if session == nil {
            throw VoiceError(L("Could not start recognition. ") + String(cString: error))
        }
        // Give the VAD 160 ms of baseline even when speech begins at sample zero.
        // These are synthetic frames, so the microphone doesn't need a pre-roll.
        _ = try push(Array(repeating: 0, count: 2_560))
    }

    /// nil means the recognizer hasn't revised any words in this buffer.
    func push(_ samples: [Float]) throws -> String? {
        guard let session else { throw VoiceError(L("Dictation has already stopped.")) }
        let events = tinyasr_session_push(session, samples, samples.count)
        guard try consume(events) else { return nil }
        return transcript.text
    }

    func finish() throws -> String {
        guard let session else { throw VoiceError(L("Dictation has already stopped.")) }
        defer { cancel() }
        _ = try consume(tinyasr_session_finish(session))
        return transcript.committed.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func cancel() {
        if let session { tinyasr_session_free(session) }
        session = nil
        transcript = Transcript()
    }

    private func consume(_ pointer: UnsafePointer<CChar>?) throws -> Bool {
        guard let pointer else { throw VoiceError(L("The model returned no result.")) }
        if pointer[0] == 91 && pointer[1] == 93 { return false } // []
        do {
            try transcript.apply(Data(bytes: pointer, count: strlen(pointer)))
            return true
        } catch {
            throw VoiceError(L("Could not read the model output."))
        }
    }
}
