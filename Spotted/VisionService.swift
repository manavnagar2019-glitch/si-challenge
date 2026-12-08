import Foundation

/// Backends that `vision/main.py` (Tim's branch) accepts with `--model`.
/// Gemini needs `GEMINI_API_KEY` in the app's environment
/// (Product > Scheme > Edit Scheme > Run > Environment Variables) and sends
/// the photo to Google.
enum VisionModel: String, CaseIterable, Identifiable {
    case gemini

    var id: String { rawValue }

    var label: String {
        switch self {
        case .gemini: "Gemini (sends the photo to Google)"
        }
    }
}

enum VisionError: LocalizedError {
    case unavailableOnThisDevice
    case helperNotSetUp(String)
    case failed(String)
    case emptyResult

    var errorDescription: String? {
        switch self {
        case .unavailableOnThisDevice:
            "AI description runs only in the Mac app for now. Type a description instead."
        case .helperNotSetUp(let detail):
            "The Python vision helper isn't set up (\(detail)). See vision setup in the README, or type a description."
        case .failed(let message):
            "The model couldn't describe this photo: \(message) Type a description instead."
        case .emptyResult:
            "The model returned no description. Type one instead."
        }
    }
}

#if os(macOS)
import ImageIO
import UniformTypeIdentifiers

/// Runs the team's Python vision prototype (`vision/main.py`) on this Mac.
/// The photo stays on this Mac; only the returned text is used, as an
/// editable suggestion.
final class VisionJob {
    private var process: Process?
    private let lock = NSLock()

    /// The repository root: `SPOTTED_REPO_ROOT` if set, otherwise the folder
    /// this source file was built from.
    static var repositoryRoot: URL {
        if let override = ProcessInfo.processInfo.environment["SPOTTED_REPO_ROOT"], !override.isEmpty {
            return URL(fileURLWithPath: override)
        }
        return URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    }

    /// `SPOTTED_VISION_PYTHON` if set, otherwise `vision/.venv/bin/python`.
    static var pythonExecutable: URL {
        if let override = ProcessInfo.processInfo.environment["SPOTTED_VISION_PYTHON"], !override.isEmpty {
            return URL(fileURLWithPath: override)
        }
        return repositoryRoot.appendingPathComponent("vision/.venv/bin/python")
    }

    func describe(photo: Data, model: VisionModel) async throws -> String {
        let fileManager = FileManager.default
        let visionDirectory = Self.repositoryRoot.appendingPathComponent("vision")
        let script = visionDirectory.appendingPathComponent("main.py")
        let python = Self.pythonExecutable
        guard fileManager.fileExists(atPath: script.path) else {
            throw VisionError.helperNotSetUp("missing \(script.path)")
        }
        guard fileManager.isExecutableFile(atPath: python.path) else {
            throw VisionError.helperNotSetUp("no Python at \(python.path)")
        }

        let workDirectory = fileManager.temporaryDirectory
            .appendingPathComponent("spotted-vision-\(UUID().uuidString)")
        try fileManager.createDirectory(at: workDirectory, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: workDirectory) }

        // Pillow can't open HEIC without an extra plugin, so hand it a JPEG.
        let imageURL = workDirectory.appendingPathComponent("photo.jpg")
        try Self.writeJPEG(photo, to: imageURL)
        let outputURL = workDirectory.appendingPathComponent("result.json")
        let errorURL = workDirectory.appendingPathComponent("stderr.txt")
        fileManager.createFile(atPath: errorURL.path, contents: nil)
        let errorHandle = try FileHandle(forWritingTo: errorURL)
        defer { try? errorHandle.close() }

        let process = Process()
        process.executableURL = python
        process.arguments = [script.path, imageURL.path, "--output", outputURL.path, "--model", model.rawValue]
        process.currentDirectoryURL = visionDirectory
        process.standardOutput = FileHandle.nullDevice
        process.standardError = errorHandle

        let status: Int32 = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                process.terminationHandler = { finished in
                    continuation.resume(returning: finished.terminationStatus)
                }
                do {
                    lock.lock()
                    self.process = process
                    lock.unlock()
                    try process.run()
                } catch {
                    process.terminationHandler = nil
                    continuation.resume(throwing: VisionError.helperNotSetUp(error.localizedDescription))
                }
            }
        } onCancel: {
            self.cancel()
        }
        lock.lock()
        self.process = nil
        lock.unlock()
        try Task.checkCancellation()

        guard status == 0 else {
            let stderr = (try? String(contentsOf: errorURL, encoding: .utf8)) ?? ""
            let lastLine = stderr
                .split(whereSeparator: \.isNewline)
                .last
                .map(String.init) ?? "exit code \(status)"
            throw VisionError.failed(lastLine)
        }

        struct VisionOutput: Decodable {
            struct VLM: Decodable { let description: String? }
            let vlm: VLM
        }
        let result = try JSONDecoder().decode(VisionOutput.self, from: Data(contentsOf: outputURL))
        guard let description = result.vlm.description?
            .trimmingCharacters(in: .whitespacesAndNewlines), !description.isEmpty else {
            throw VisionError.emptyResult
        }
        return description
    }

    func cancel() {
        lock.lock()
        let running = process
        lock.unlock()
        if running?.isRunning == true { running?.terminate() }
    }

    private static func writeJPEG(_ data: Data, to url: URL) throws {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let destination = CGImageDestinationCreateWithURL(
                url as CFURL, UTType.jpeg.identifier as CFString, 1, nil
              ) else {
            throw VisionError.failed("The photo could not be read.")
        }
        // Copies the image with its orientation so Pillow can rotate it.
        CGImageDestinationAddImageFromSource(destination, source, 0, nil)
        guard CGImageDestinationFinalize(destination) else {
            throw VisionError.failed("The photo could not be converted to JPEG.")
        }
    }
}
#endif
