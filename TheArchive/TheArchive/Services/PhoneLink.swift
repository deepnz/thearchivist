import Foundation
import Combine
import Network

/// A page for a phone or a computer on the same network, to paste a list of
/// titles into and to save the library from.
///
/// Typing on a TV is slow, and tvOS has no files to open. The page exists only
/// while the screen that shows its address is open, and only at an address with
/// a code in it that is new each time, so nobody else on the network comes
/// across it.
@MainActor
final class PhoneLink: ObservableObject {

    enum State: Equatable {
        case starting
        case ready(URL)
        /// No network, or none that lets others in.
        case failed
    }

    @Published private(set) var state: State = .starting

    /// Takes a list in, and returns how many titles are in it.
    var onImport: (_ text: String, _ isWanted: Bool) -> Int = { _, _ in 0 }
    var export: () -> String = { "" }

    private var listener: NWListener? = nil
    private var code = ""

    /// Far more than any library, and little enough to hold in memory.
    nonisolated private static let sizeLimit = 4_000_000

    func start() {
        stop()
        // Without the letters and digits that look alike.
        code = String((0..<6).map { _ in "abcdefghjkmnpqrstuvwxyz23456789".randomElement()! })
        guard let listener = try? NWListener(using: .tcp) else {
            state = .failed
            return
        }
        self.listener = listener
        listener.newConnectionHandler = { [weak self] connection in
            MainActor.assumeIsolated { self?.serve(connection) }
        }
        listener.stateUpdateHandler = { [weak self] state in
            MainActor.assumeIsolated { self?.changed(to: state) }
        }
        listener.start(queue: .main)
    }

    func stop() {
        listener?.cancel()
        listener = nil
        state = .starting
    }

    private func changed(to state: NWListener.State) {
        switch state {
        case .ready:
            guard let port = listener?.port?.rawValue, let address = Self.address(),
                  let url = URL(string: "http://\(address):\(port)/\(code)") else {
                self.state = .failed
                return
            }
            self.state = .ready(url)
        case .failed, .waiting:
            self.state = .failed
        default:
            break
        }
    }

    // MARK: - Answering

    private func serve(_ connection: NWConnection) {
        connection.start(queue: .main)
        receive(from: connection, soFar: Data())
        // One that never finishes its request is not kept.
        DispatchQueue.main.asyncAfter(deadline: .now() + 60) { connection.cancel() }
    }

    private func receive(from connection: NWConnection, soFar: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] data, _, isComplete, error in
            MainActor.assumeIsolated {
                guard let self, self.listener != nil else { return connection.cancel() }
                let received = soFar + (data ?? Data())
                if received.count > Self.sizeLimit {
                    self.send(HTTPMessage.response(status: "413 Content Too Large", body: "Too large."), to: connection)
                } else if let request = HTTPMessage(received) {
                    self.send(self.answer(to: request), to: connection)
                } else if isComplete || error != nil {
                    connection.cancel()
                } else {
                    self.receive(from: connection, soFar: received)
                }
            }
        }
    }

    private func send(_ response: Data, to connection: NWConnection) {
        connection.send(content: response, completion: .contentProcessed { _ in connection.cancel() })
    }

    private func answer(to request: HTTPMessage) -> Data {
        switch (request.method, request.path) {
        case ("GET", "/\(code)"):
            return HTTPMessage.response(type: "text/html", body: PhonePage.form(code: code))
        case ("GET", "/\(code)/library.csv"):
            // The mark at the start tells Excel that it is UTF-8.
            return HTTPMessage.response(type: "text/csv", fileName: "The Archivist library.csv", body: "\u{FEFF}" + export())
        case ("POST", "/\(code)/owned"), ("POST", "/\(code)/wanted"):
            let count = onImport(request.body, request.path.hasSuffix("wanted"))
            return HTTPMessage.response(body: PhonePage.outcome(count))
        default:
            return HTTPMessage.response(status: "404 Not Found", body: "Not found. The address is on the TV.")
        }
    }

    /// This Apple TV's address on the local network.
    private static func address() -> String? {
        var list: UnsafeMutablePointer<ifaddrs>? = nil
        guard getifaddrs(&list) == 0 else { return nil }
        defer { freeifaddrs(list) }
        var found: [String: String] = [:]
        for entry in sequence(first: list, next: { $0?.pointee.ifa_next }) {
            guard let entry = entry?.pointee, let address = entry.ifa_addr,
                  address.pointee.sa_family == sa_family_t(AF_INET),
                  entry.ifa_flags & UInt32(IFF_LOOPBACK) == 0 else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(address, socklen_t(address.pointee.sa_len), &host, socklen_t(host.count),
                              nil, 0, NI_NUMERICHOST) == 0 else { continue }
            found[String(cString: entry.ifa_name)] = String(cString: host)
        }
        // Ethernet and Wi-Fi are en0 and en1. Others lead nowhere useful.
        return found.filter { $0.key.hasPrefix("en") }.min { $0.key < $1.key }?.value
    }
}
