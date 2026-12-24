import Foundation
import Network
import RoyalVNCKit
import XCTest
@testable import TailRemote

/// Runs the production RoyalVNCKit transport and renderer over a loopback-only
/// connection. This fixture acknowledges the synthetic ARD response by size.
/// No Mac, user password, private key or system screen-sharing settings are used.
@MainActor
final class LoopbackSessionTests: XCTestCase {
    func testAppleHandshakeTwoFramesAndBidirectionalInput() async throws {
        let options = NWParameters.tcp
        options.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: .any)
        let listener = try NWListener(using: options)
        let ready = expectation(description: "Loopback is listening")
        let accepted = expectation(description: "Client connected")
        var acceptedSocket: NWConnection?
        listener.stateUpdateHandler = { state in
            if case .ready = state { ready.fulfill() }
        }
        listener.newConnectionHandler = { socket in
            Task { @MainActor in
                acceptedSocket = socket
                socket.start(queue: .main)
                accepted.fulfill()
            }
        }
        listener.start(queue: .main)
        defer { listener.cancel() }
        await fulfillment(of: [ready], timeout: 4)
        let port = try XCTUnwrap(listener.port)
        let store = TestPasswordStore()
        let session = VNCSession(passwordStore: store, routeIsAvailable: { $0 == "127.0.0.1" })
        session.connect(hostname: "127.0.0.1", port: port.rawValue, username: "test",
                        password: "synthetic-only", rememberPassword: true)
        defer { session.disconnect() }
        await fulfillment(of: [accepted], timeout: 4)
        let socket = try XCTUnwrap(acceptedSocket)
        listener.cancel()
        let timeout = Task {
            do { try await Task.sleep(for: .seconds(18)) } catch { return }
            socket.cancel()
        }
        defer { timeout.cancel(); socket.cancel() }
        let peer = MacFixture(socket: socket)
        try await peer.send(Array("RFB 003.889\n".utf8))
        try await peer.expect(Array("RFB 003.008\n".utf8))
        try await peer.send([1, 30])
        try await peer.expect([30])
        try await peer.send(Array(Self.publicParameters))
        _ = try await peer.read(128 + 256)
        XCTAssertEqual(store.saveCount, 0)
        try await peer.send([0, 0, 0, 0])
        try await peer.expect([1])

        // 32×24, true colour BGRA, name "Mac".
        try await peer.send([0, 32, 0, 24, 32, 24, 0, 1, 0, 255, 0, 255, 0, 255, 16, 8, 0, 0, 0, 0,
                             0, 0, 0, 3, 77, 97, 99])
        let format = try await peer.read(20)
        XCTAssertEqual(Array(format.prefix(6)), [0, 0, 0, 0, 32, 24])
        let encodings = try await peer.read(4)
        XCTAssertEqual(encodings.first, 2)
        let count = Int(encodings[2]) * 256 + Int(encodings[3])
        let encodingList = try await peer.read(count * 4)
        XCTAssertEqual(Array(encodingList.prefix(8)), [0, 0, 0, 1, 0, 0, 0, 16])
        try await peer.expect([3, 0, 0, 0, 0, 0, 0, 32, 0, 24])

        let header: [UInt8] = [0, 0, 0, 1, 0, 0, 0, 0, 0, 32, 0, 24, 0, 0, 0]
        let raw = Array(Array(repeating: [0x55, 0x83, 0x11, 0] as [UInt8], count: 32 * 24).joined())
        try await peer.send(header + [0] + raw)
        let next: [UInt8] = [3, 1, 0, 0, 0, 0, 0, 32, 0, 24]
        try await peer.expect(next)
        try await waitFor { session.state == .connected }
        let first = try XCTUnwrap(session.framebufferImage)
        XCTAssertEqual(first.width, 32)
        XCTAssertEqual(first.height, 24)
        XCTAssertEqual(store.saveCount, 1)
        let firstPixel = try sample(first)
        // ZRLE single solid tile, zlib sync flush of [1, 0x22, 0x44, 0xe0].
        try await peer.send(header + [16, 0, 0, 0, 12, 120, 156, 98, 84, 114, 121, 0, 0, 0, 0, 255, 255])
        try await peer.expect(next)
        try await waitFor { session.framebufferImage !== first }
        let nextPixel = try sample(XCTUnwrap(session.framebufferImage))
        XCTAssertNotEqual(firstPixel, nextPixel)

        session.movePointer(to: CGPoint(x: 12, y: 7))
        session.click(.left)
        session.click(.right)
        for mask: UInt8 in [0, 1, 0, 4, 0] {
            try await peer.expect([5, mask, 0, 12, 0, 7])
        }
        session.sendText("ą\n")
        session.press(.command("c"))
        for (down, symbol): (UInt8, UInt32) in [(1, 0x01000105), (0, 0x01000105), (1, 0xff0d), (0, 0xff0d),
                                              (1, 0xffed), (1, 99), (0, 99), (0, 0xffed)] {
            let code = withUnsafeBytes(of: symbol.bigEndian) { Array($0) }
            try await peer.expect([4, down, 0, 0] + code)
        }

        // A DesktopSize update during a drag must clear the RFB button mask.
        session.mouseDown(.left)
        try await peer.expect([5, 1, 0, 12, 0, 7])
        try await peer.send([0, 0, 0, 1, 0, 0, 0, 0, 0, 24, 0, 24, 255, 255, 255, 33])
        try await waitFor { session.state == .loadingDesktop }
        let resizedRequest: [UInt8] = [3, 0, 0, 0, 0, 0, 0, 24, 0, 24]
        let released: [UInt8] = [5, 0, 0, 12, 0, 7]
        let events = try await peer.read(resizedRequest.count + released.count)
        // The transport can request the frame before the main actor releases the drag.
        XCTAssertTrue(events == resizedRequest + released || events == released + resizedRequest)
        session.mouseUp(.left) // Late cancellation from the old view must be harmless.
        let resizedHeader: [UInt8] = [0, 0, 0, 1, 0, 0, 0, 0, 0, 24, 0, 24, 0, 0, 0, 0]
        try await peer.send(resizedHeader + raw.prefix(24 * 24 * 4))
        try await peer.expect([3, 1, 0, 0, 0, 0, 0, 24, 0, 24])
        try await waitFor { session.state == .connected }
        XCTAssertEqual(session.framebufferImage?.width, 24)
        session.movePointer(to: CGPoint(x: 8, y: 6))
        try await peer.expect([5, 0, 0, 8, 0, 6])

        socket.cancel()
        try await waitFor { session.state == .disconnected }
        XCTAssertNil(session.framebufferImage)
        XCTAssertFalse(session.showsRemoteScreen)
        XCTAssertNotNil(session.lastError)
    }

    private func sample(_ image: CGImage) throws -> [UInt8] {
        let context = try XCTUnwrap(CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8,
                                             bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
                                             bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        let data = try XCTUnwrap(context.data).assumingMemoryBound(to: UInt8.self)
        return Array(UnsafeBufferPointer(start: data, count: 3))
    }

    private func waitFor(_ predicate: () -> Bool) async throws {
        for _ in 0..<250 {
            if predicate() { return }
            try await Task.sleep(for: .milliseconds(10))
        }
        throw URLError(.timedOut)
    }

    // Public ffdhe2048 parameters and a disposable OpenSSL-generated public key.
    private static let publicParameters = Data(base64Encoded: """
        AAIBAP//////////rfhUWKK7Spqv3FYgJz088di5xYPOLTaVqeE2QRRkM/vMk53OJJs++X0v42Nj
        DHXY9oGyAq7EYXrT3x7V1f1lYSQz9R9fBm7QhWNlVT3tGvO1VxNef1fJNZhPDHDg5ot34qaJ2vPv
        6HId8VihNq3nNTCsyk9IOnl6vAqxgrMk+2HRCKlLssjj+7lq2rdg1/RoHU9Co945TfSuVu3nY3K7
        GQsHp8juCm1wngL84c334uzANATNKDQvYZFy/pzphYP/jk8SMu7ygYPD/jsbTG+tczu1/LwuwiAF
        xY7xg30Wg7LG80omwbLv+ohrQjhhKFyX//////////8g1luzaaNyZkKwu9+H9Vu6eGorPgpawoP1
        29RzLZFSjeeJU61wP0I9cuua99PpfH2rJ+7c1BK3YYG7zc43Ksm9y62CxbGrfd0F1Wf/VLskOzbz
        e87b3MfwpA7EqE4lVvIfyHOLFDTswhQXN1P1DtVjFbBIRRpYtuM/+NUJXtbx4CAbyJ6wAVgN4A97
        9Fp/tQg7ILfboa2iNKN0COIukPYApW/f7nNFOWs7KqYCsSUay2ScxrLL9i7lHxpkLgn/aPp9R8+Y
        Oe0zl5njz9EkfxO7XuQZJR7OaZwvKWgdrTaZazfRPxD2Lh0IK6QhzvF0dh9rIr1TrLtwWbqgQBhs
        LHhW
        """, options: .ignoreUnknownCharacters)!
}

private struct MacFixture {
    let socket: NWConnection

    func send(_ bytes: [UInt8]) async throws {
        try await withCheckedThrowingContinuation { (reply: CheckedContinuation<Void, Error>) in
            socket.send(content: Data(bytes), completion: .contentProcessed { error in
                if let error { reply.resume(throwing: error) }
                else { reply.resume() }
            })
        }
    }

    func read(_ length: Int) async throws -> [UInt8] {
        try await withCheckedThrowingContinuation { reply in
            socket.receive(minimumIncompleteLength: length, maximumLength: length) { data, _, _, error in
                if let error { reply.resume(throwing: error) }
                else if let data, data.count == length { reply.resume(returning: Array(data)) }
                else { reply.resume(throwing: URLError(.networkConnectionLost)) }
            }
        }
    }

    func expect(_ bytes: [UInt8], file: StaticString = #filePath, line: UInt = #line) async throws {
        let received = try await read(bytes.count)
        XCTAssertEqual(received, bytes, file: file, line: line)
    }
}
