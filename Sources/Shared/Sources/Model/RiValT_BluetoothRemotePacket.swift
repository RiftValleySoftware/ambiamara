/*
 © Copyright 2026, The Great Rift Valley Software Company. All rights reserved.
 This code is proprietary and is not licensed for reuse.
 */

import CoreBluetooth
import Foundation

/// The encrypted Bluetooth channel identifiers and message framing shared by iPad, Mac and Watch.
enum RiValT_BluetoothRemotePacket {
    /// A distinct advertised service identifies the host even if Bluetooth omits its local name.
    enum HostKind: String, CaseIterable, Codable {
        case iPad = "ipad"
        case mac

        var serviceID: CBUUID {
            switch self {
            case .iPad: return CBUUID(string: "0250A104-0738-42F6-BF10-847791B599CA")
            case .mac: return CBUUID(string: "B93BDB2F-028C-4325-8CC0-C0E2FCCBBAEF")
            }
        }

        static let services = allCases.map(\.serviceID)

        /// The advertised name can be omitted or replaced by the system.
        static func advertised(in data: [String: Any]) -> Self? {
            let ids = (data[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] ?? [])
                + (data[CBAdvertisementDataOverflowServiceUUIDsKey] as? [CBUUID] ?? [])
            return allCases.first { ids.contains($0.serviceID) }
        }

        /// Existing iPad selections and complication samples predate the host kind.
        func complicationSource(id: UUID?) -> String {
            "\(rawValue)-\(id?.uuidString ?? "unknown")"
        }
    }

    /// The characteristic UUID for writes from the Watch and indications from the host.
    static let channelID = CBUUID(string: "5585507D-1321-41A2-944C-78BFC934D4FD")
    /// The byte at the start of a packet fragment or a stand-alone control indication.
    enum Code: UInt8 {
        /// The first fragment of a multi-fragment packet.
        case begin = 1
        /// An intermediate fragment carrying the same request ID.
        case continuation
        /// The final fragment of a multi-fragment packet.
        case end
        /// A complete packet that fits in one fragment.
        case whole
        /// A hint that the Watch should request a new timer snapshot.
        case changed
        /// A pairing code the wearer can compare with the host's prompt.
        case authorization
        /// Confirmation that the Watch can use the request channel.
        case ready
        /// Rejection of a Watch's pairing or subscription attempt.
        case denied
    }
    /// The maximum size in bytes of a serialized request or reply.
    private static let maximumPacket = 16_384
    /// The optional request key carrying the Watch's display name.
    static let watchNameKey = "watchName"
    /// Serializes the message as a binary property list if it fits the packet size limit.
    static func encode(_ message: [String: Any]) -> Data? {
        guard let data = try? PropertyListSerialization.data(fromPropertyList: message, format: .binary, options: 0),
              data.count <= maximumPacket else { return nil }
        return data
    }

    /// Splits a payload into Bluetooth writes or indications that fit the link's byte limit.
    ///
    /// Each fragment carries a one-byte code and a four-byte request ID.
    static func frames(_ data: Data, id: UInt32, mtu: Int) -> [Data] {
        let capacity = mtu - 5
        guard capacity > 0, !data.isEmpty else { return [] }
        return stride(from: 0, to: data.count, by: capacity).map { offset in
            let end = min(data.count, offset + capacity)
            let code: Code = offset == 0 ? (end == data.count ? .whole : .begin) : (end == data.count ? .end : .continuation)
            var value = Data([code.rawValue, UInt8(truncatingIfNeeded: id >> 24), UInt8(truncatingIfNeeded: id >> 16),
                              UInt8(truncatingIfNeeded: id >> 8), UInt8(truncatingIfNeeded: id)])
            value.append(contentsOf: data[offset..<end])
            return value
        }
    }

    /// Reassembles fragments of one request or response and validates the completed property list.
    struct Assembly {
        /// The request ID of the packet being assembled.
        var id: UInt32?
        /// The payload bytes collected for the current packet.
        var bytes = Data()

        /// Accepts a matching fragment and returns the request ID and message when a packet is complete.
        mutating func accept(_ frame: Data) -> (UInt32, [String: Any])? {
            guard frame.count >= 6, let code = Code(rawValue: frame[0]) else { return nil }
            let token = frame[1..<5].reduce(UInt32.zero) { ($0 << 8) | UInt32($1) }
            switch code {
            case .whole, .begin:
                bytes.removeAll(keepingCapacity: true)
                id = token
            case .continuation, .end:
                guard id == token else { return nil }
            default: return nil
            }
            guard bytes.count + frame.count - 5 <= maximumPacket else {
                self = Assembly()
                return nil
            }
            bytes.append(contentsOf: frame.dropFirst(5))
            guard code == .whole || code == .end else { return nil }
            defer { self = Assembly() }
            guard let message = try? PropertyListSerialization.propertyList(from: bytes, options: [], format: nil) as? [String: Any] else { return nil }
            return (token, message)
        }
    }
}

#if DEBUG && targetEnvironment(simulator)
import Darwin

/// Carries one remote request and reply per UDP datagram between simulators on this Mac.
final class RiValT_SimulatorRemote {
    typealias Message = [String: Any]
    private let token: String
    private let port: UInt16
    private var listener: DispatchSourceRead?

    init?() {
        let env = ProcessInfo.processInfo.environment
        guard let token = env["RVT_SIM_REMOTE_TOKEN"], UUID(uuidString: token) != nil,
              let value = env["RVT_SIM_REMOTE_PORT"], let port = UInt16(value), port > 1023 else { return nil }
        self.token = token
        self.port = port
    }

    private var address: sockaddr_in {
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = port.bigEndian
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        return address
    }

    private func encode(_ message: Message) -> Data? {
        try? PropertyListSerialization.data(fromPropertyList: ["token": token, "message": message], format: .binary, options: 0)
    }

    private func receive(_ fd: Int32, from peer: inout sockaddr_in) -> Message? {
        var bytes = [UInt8](repeating: 0, count: 65535)
        var size = socklen_t(MemoryLayout<sockaddr_in>.size)
        let count = withUnsafeMutablePointer(to: &peer) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { recvfrom(fd, &bytes, bytes.count, 0, $0, &size) }
        }
        guard count > 0, let packet = try? PropertyListSerialization.propertyList(from: Data(bytes.prefix(count)), format: nil) as? Message,
              packet["token"] as? String == token else { return nil }
        return packet["message"] as? Message
    }

    private func send(_ data: Data, to destination: sockaddr_in, on fd: Int32) -> Bool {
        var peer = destination
        return withUnsafePointer(to: &peer) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { addr in
                data.withUnsafeBytes { sendto(fd, $0.baseAddress, $0.count, 0, addr, socklen_t(MemoryLayout<sockaddr_in>.size)) == $0.count }
            }
        }
    }

    func listen(_ answer: @escaping (Message, @escaping (Message) -> Void) -> Void) {
        guard listener == nil else { return }
        let fd = socket(AF_INET, SOCK_DGRAM, 0)
        guard fd >= 0 else { return }
        var local = address
        let result = withUnsafePointer(to: &local) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { Darwin.bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
        }
        guard result == 0 else { close(fd); return }
        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: .main)
        source.setCancelHandler { close(fd) }
        source.setEventHandler { [weak self] in
            var peer = sockaddr_in()
            guard let self, let message = self.receive(fd, from: &peer) else { return }
            answer(message) { response in
                if let data = self.encode(response) { _ = self.send(data, to: peer, on: fd) }
            }
        }
        listener = source
        source.resume()
    }

    func request(_ message: Message, reply: @escaping (Message) -> Void, failure: @escaping () -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let fd = socket(AF_INET, SOCK_DGRAM, 0)
            guard fd >= 0 else { DispatchQueue.main.async(execute: failure); return }
            defer { close(fd) }
            var timeout = timeval(tv_sec: 2, tv_usec: 0)
            var peer = sockaddr_in()
            guard setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout.size(ofValue: timeout))) == 0,
                  let data = self.encode(message), self.send(data, to: self.address, on: fd),
                  let response = self.receive(fd, from: &peer) else { DispatchQueue.main.async(execute: failure); return }
            DispatchQueue.main.async { reply(response) }
        }
    }

    deinit { listener?.cancel() }
}
#endif
