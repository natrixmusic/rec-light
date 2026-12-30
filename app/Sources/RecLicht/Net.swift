import Darwin
import Foundation
import Kern

/// Luistert op een poort van deze computer en stuurt seintjes terug. Niets komt van buiten.
final class Lijn {
    private let fd: Int32
    private var bron: DispatchSourceRead?

    init?(poort: UInt16, hoor: @escaping @MainActor (Data, UInt16) -> Void) {
        fd = socket(AF_INET, SOCK_DGRAM, 0)
        guard fd >= 0 else { return nil }
        var a = Lijn.adres(poort)
        let ok = withUnsafePointer(to: &a) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) } }
        guard ok == 0 else { close(fd); return nil }
        _ = fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) | O_NONBLOCK)
        let f = fd, b = DispatchSource.makeReadSource(fileDescriptor: fd, queue: .main)
        b.setEventHandler {
            var buf = [UInt8](repeating: 0, count: 2048), van = sockaddr_in(), l = socklen_t(MemoryLayout<sockaddr_in>.size)
            while true {
                let n = withUnsafeMutablePointer(to: &van) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { recvfrom(f, &buf, buf.count, 0, $0, &l) } }
                guard n > 0 else { break }
                let d = Data(buf[0..<n]), p = UInt16(bigEndian: van.sin_port)
                MainActor.assumeIsolated { hoor(d, p) }
            }
        }
        b.setCancelHandler { close(f) }
        b.resume()
        bron = b
    }
    deinit { bron?.cancel() }

    func stuur(_ d: Data, naar poort: UInt16) {
        var a = Lijn.adres(poort)
        _ = d.withUnsafeBytes { p in withUnsafePointer(to: &a) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { sendto(fd, p.baseAddress, d.count, 0, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) } } }
    }

    private static func adres(_ poort: UInt16) -> sockaddr_in {
        var a = sockaddr_in()
        a.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        a.sin_family = sa_family_t(AF_INET)
        a.sin_port = poort.bigEndian
        a.sin_addr.s_addr = inet_addr("127.0.0.1")
        return a
    }
}

/// Praat met Home Assistant op het thuisnetwerk.
enum Thuis {
    private static let sessie: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 4
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        c.waitsForConnectivity = false
        return URLSession(configuration: c)
    }()

    static func meld(_ i: Instellingen, _ waar: Waar) async -> Bool {
        guard let u = i.haak else { return false }
        var q = URLRequest(url: u)
        q.httpMethod = "POST"
        q.setValue("application/json", forHTTPHeaderField: "Content-Type")
        q.httpBody = try? JSONSerialization.data(withJSONObject: bericht(waar))
        return await ok(q)
    }
    static func leeft(_ i: Instellingen) async -> Bool {
        guard let u = i.levensteken else { return false }
        return await ok(URLRequest(url: u))
    }
    /// Het IP-adres bij een naam. Dat kan seconden duren, dus nooit op de hoofddraad.
    static func nummer(_ naam: String) async -> String? {
        await Task.detached(priority: .utility) { () -> String? in
            var vraag = addrinfo(), eerste: UnsafeMutablePointer<addrinfo>?
            vraag.ai_family = AF_INET
            vraag.ai_socktype = SOCK_STREAM
            guard getaddrinfo(naam, nil, &vraag, &eerste) == 0, let a = eerste else { return nil }
            defer { freeaddrinfo(a) }
            var tekst = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(a.pointee.ai_addr, a.pointee.ai_addrlen, &tekst, socklen_t(tekst.count), nil, 0, NI_NUMERICHOST) == 0 else { return nil }
            return String(cString: tekst)
        }.value
    }
    private static func ok(_ q: URLRequest) async -> Bool {
        guard let (_, a) = try? await sessie.data(for: q), let h = a as? HTTPURLResponse else { return false }
        return h.statusCode == 200
    }
}
