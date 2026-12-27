import AppKit

/// The status item owns the one counter. The window process lasts only while it
/// has a surface. Its only connection is two inherited, unnamed pipes.
enum Surface: Codable {
  case overview
  case settings
  case panel(CGRect)
  #if QA
    case close
  #endif
}

enum Action: Codable {
  case snapshot(live: Bool)
  case tick, check, pause, resume, consent
  case configure(Preferences)
  case flush
  case invalidated(ClosedRange<Int>, reset: Bool)
  case quit
}

struct Request: Codable {
  let action: Action
  let device: String
}

struct Update: Codable {
  var running: Bool
  var secure: Bool
  var authorized: Bool
  var accepted: Bool
  var enabled: Bool
  var rate: Int
  var globalRate: Int
  var version: Int
  var failure: String?
  var delta: [Hour: Metrics]
  var pending: [Hour: Metrics]?
  var live: LiveSession?
}

private enum Packet: Codable {
  case show(Surface)
  case reply(Update)
}

private enum Wire {
  // A write larger than the pipe capacity may arrive in multiple reads.
  static func send<T: Encodable>(_ object: T, to file: FileHandle) throws {
    let data = try JSONEncoder().encode(object)
    var size = UInt32(data.count).bigEndian
    var frame = Data(bytes: &size, count: 4)
    frame.append(data)
    try file.write(contentsOf: frame)
  }

  static func receive<T: Decodable>(_ file: FileHandle) throws -> T {
    func read(_ count: Int) throws -> Data {
      var result = Data()
      while result.count < count {
        guard let bytes = try file.read(upToCount: count - result.count), !bytes.isEmpty else {
          throw CocoaError(.fileReadUnknown)
        }
        result.append(bytes)
      }
      return result
    }
    let count = try read(4).reduce(0) { ($0 << 8) | Int($1) }
    guard count > 0 && count <= 128 * 1024 * 1024 else { throw StoreError.invalidArchive }
    return try JSONDecoder().decode(T.self, from: read(count))
  }
}

@MainActor final class InterfaceProcess {
  private let process = Process()
  private let input = Pipe(), output = Pipe()
  private let sender = DispatchQueue(label: "KeyTrace.window.write")
  var onExit: () -> Void = {}
  var answer: (Request) -> Update?
  var running: Bool { process.isRunning }

  init(answer: @escaping (Request) -> Update?) throws {
    self.answer = answer
    process.executableURL = Bundle.main.executableURL
    process.arguments = ["--interface"]
    process.standardInput = input
    process.standardOutput = output
    process.terminationHandler = { [weak self] _ in
      DispatchQueue.main.async { [weak self] in self?.onExit() }
    }
    try process.run()
    let read = output.fileHandleForReading
    DispatchQueue.global(qos: .userInitiated).async { [weak self] in
      do {
        while true {
          let request: Request = try Wire.receive(read)
          DispatchQueue.main.async { [weak self] in
            guard let self, let update = self.answer(request) else { return }
            self.send(.reply(update))
          }
        }
      } catch {
        // Normal EOF on close, or a broken channel. Never restart a listener.
        DispatchQueue.main.async { [weak self] in self?.close() }
      }
    }
  }

  func show(_ surface: Surface) { send(.show(surface)) }

  private func send(_ packet: Packet) {
    let write = input.fileHandleForWriting
    sender.async {
      do { try Wire.send(packet, to: write) } catch { try? write.close() }
    }
  }

  func close() {
    let write = input.fileHandleForWriting
    sender.async { try? write.close() }
  }
}

/// All reads on this side are serialized on the interface main thread.
/// An open request arriving during a query is handled after that query.
@MainActor final class InterfaceLink {
  private let input = FileHandle.standardInput
  private let output = FileHandle.standardOutput
  private var source: DispatchSourceRead?
  var onShow: (Surface) -> Void = { _ in }
  private var closed = false

  func start() {
    let source = DispatchSource.makeReadSource(fileDescriptor: input.fileDescriptor, queue: .main)
    source.setEventHandler { [weak self] in
      guard let self else { return }
      var fd = pollfd(fd: self.input.fileDescriptor, events: Int16(POLLIN), revents: 0)
      guard poll(&fd, 1, 0) > 0 else { return }
      do {
        let packet: Packet = try Wire.receive(self.input)
        if case .show(let surface) = packet { self.onShow(surface) }
      } catch { self.finish() }
    }
    self.source = source
    source.resume()
  }

  private func finish() {
    guard !closed else { return }
    closed = true
    source?.cancel()
    DispatchQueue.main.async { NSApp.terminate(nil) }
  }

  func request(_ action: Action, device: String) -> Update? {
    guard !closed else { return nil }
    do {
      try Wire.send(Request(action: action, device: device), to: output)
      // For Quit, wait for the host to finish saving and close the pipe.
      // Exiting first could discard the last request during child teardown.
      while true {
        let packet: Packet = try Wire.receive(input)
        switch packet {
        case .reply(let update): return update
        case .show(let surface):
          DispatchQueue.main.async { [weak self] in self?.onShow(surface) }
        }
      }
    } catch {
      finish()
      return nil
    }
  }
}
