import Foundation
import Network

@MainActor
final class LoopbackFixture {
    struct ProxyResponse {
        // Include any immediately following world data in the last write.
        let writes: [Data]
        var initialDelay: Duration = .zero
        var writeInterval: Duration = .milliseconds(50)
    }

    let listener: NWListener
    private(set) var connections: [NWConnection] = []
    private(set) var received: [Data] = []
    private(set) var closed: Set<Int> = []
    private let proxyResponse: ProxyResponse?
    private var proxyReplies: [Int: Task<Void, Error>] = [:]
    private var stopped = false

    init(proxyResponse: ProxyResponse? = nil) throws {
        self.proxyResponse = proxyResponse
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        listener = try NWListener(using: parameters)
        listener.newConnectionHandler = { [weak self] connection in
            Task { @MainActor in
                guard let self, !self.stopped else {
                    connection.cancel()
                    return
                }
                self.start(connection)
            }
        }
        listener.start(queue: .main)
    }

    func send(_ data: Data, to index: Int) {
        connections[index].send(content: data, completion: .idempotent)
    }

    // TCP can still coalesce writes. Use direct filter calls for exact read boundaries.
    func send(_ writes: [Data], to index: Int, interval: Duration = .milliseconds(50)) async throws {
        for (offset, bytes) in writes.enumerated() {
            if offset > 0 { try await Task.sleep(for: interval) }
            try Task.checkCancellation()
            guard !closed.contains(index) else { return }
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                connections[index].send(content: bytes, completion: .contentProcessed { error in
                    if let error {
                        continuation.resume(throwing: error)
                    } else {
                        continuation.resume()
                    }
                })
            }
        }
    }

    func close(_ index: Int) {
        guard closed.insert(index).inserted else { return }
        proxyReplies[index]?.cancel()
        connections[index].cancel()
    }

    func stop() {
        stopped = true
        listener.cancel()
        for index in connections.indices { close(index) }
    }

    private func start(_ connection: NWConnection) {
        let index = connections.count
        connections.append(connection)
        received.append(Data())
        connection.start(queue: .main)
        receive(connection, at: index)
    }

    private func receive(_ connection: NWConnection, at index: Int) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 4096) { [weak self] data, _, complete, error in
            Task { @MainActor in
                guard let self else { return }
                if let data { self.received[index].append(data) }
                if complete || error != nil {
                    self.close(index)
                } else if !self.closed.contains(index) {
                    self.respondToConnect(at: index)
                    self.receive(connection, at: index)
                }
            }
        }
    }

    private func respondToConnect(at index: Int) {
        guard let proxyResponse, proxyReplies[index] == nil else { return }
        let request = received[index]
        // Accept bare LF too, so a malformed request still gets a response to check.
        guard request.starts(with: Data("CONNECT ".utf8)),
              request.range(of: Data("\r\n\r\n".utf8)) != nil || request.range(of: Data("\n\n".utf8)) != nil
        else { return }
        proxyReplies[index] = Task { [weak self] in
            try await Task.sleep(for: proxyResponse.initialDelay)
            guard let self else { return }
            try await self.send(proxyResponse.writes, to: index, interval: proxyResponse.writeInterval)
        }
    }
}
