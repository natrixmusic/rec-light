import CryptoKit
import Foundation
import Kern
import Network
import Security

/// Praat met een Hue Bridge over HTTPS. Haar certificaat komt niet van een bekende uitgever. Daarom onthouden we bij het koppelen
/// haar vingerafdruk, en praten we daarna met geen enkel ander toestel.
final class HueTelefoon: NSObject, HueLijn, URLSessionDelegate, @unchecked Sendable {
    private let slot = NSLock(), sleutel: String?
    private var plek: String, afdruk: String?, vreemd = false, dicht = false
    private var sessie: URLSession!

    init(_ adres: String, sleutel: String? = nil, vinger: String? = nil) {
        plek = adres; self.sleutel = sleutel; afdruk = vinger
        super.init()
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 4
        c.httpMaximumConnectionsPerHost = 3 // meer neemt de bridge er niet aan
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        sessie = URLSession(configuration: c, delegate: self, delegateQueue: nil)
    }
    var adres: String { get { slot.withLock { plek } } set { slot.withLock { plek = newValue; vreemd = false } } }
    var vinger: String { slot.withLock { afdruk ?? "" } }
    /// Hierna vraagt hij niets meer. De sessie zelf sluiten we pas als er zeker niets meer aan begint: anders stopt macOS de app.
    func stop() {
        slot.withLock { dicht = true }
        DispatchQueue.global().asyncAfter(deadline: .now() + 10) { [sessie] in sessie?.finishTasksAndInvalidate() }
    }

    func vraag(_ methode: String, _ pad: String, _ lijf: Data?) async throws -> (Int, Data) {
        guard !slot.withLock({ dicht }), let u = URL(string: "https://" + adres + pad) else { throw HueFout.stil }
        var q = URLRequest(url: u)
        q.httpMethod = methode
        q.httpBody = lijf
        if lijf != nil { q.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        if let sleutel { q.setValue(sleutel, forHTTPHeaderField: "hue-application-key") }
        do {
            let (d, a) = try await sessie.data(for: q)
            return ((a as? HTTPURLResponse)?.statusCode ?? 0, d)
        } catch { throw slot.withLock { vreemd } ? HueFout.slot : HueFout.stil }
    }

    func urlSession(_ s: URLSession, didReceive c: URLAuthenticationChallenge, completionHandler klaar: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        guard c.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust, let t = c.protectionSpace.serverTrust,
              let blad = (SecTrustCopyCertificateChain(t) as? [SecCertificate])?.first, let k = SecCertificateCopyKey(blad), let d = SecKeyCopyExternalRepresentation(k, nil) as Data? else { klaar(.cancelAuthenticationChallenge, nil); return }
        let v = SHA256.hash(data: d).map { String(format: "%02x", $0) }.joined()
        let goed = slot.withLock { () -> Bool in
            if afdruk == nil { afdruk = v } // de eerste keer, bij het koppelen
            vreemd = afdruk != v
            return !vreemd
        }
        klaar(goed ? .useCredential : .cancelAuthenticationChallenge, goed ? URLCredential(trust: t) : nil)
    }
}

/// Mag Rec-licht van macOS op je eigen netwerk? Zodra dit zoekt, vraagt je Mac het je de eerste keer.
@MainActor final class Netmag {
    private var zoeker: NWBrowser?
    private let anders: @MainActor (Bool) -> Void
    init(_ anders: @escaping @MainActor (Bool) -> Void) { self.anders = anders }
    func begin(_ soort: String) {
        guard zoeker == nil else { return }
        let z = NWBrowser(for: .bonjour(type: soort, domain: nil), using: NWParameters())
        z.stateUpdateHandler = { [weak self] s in let m = Self.mag(s); MainActor.assumeIsolated { self?.anders(m) } }
        z.start(queue: .main); zoeker = z
    }
    func stop() { zoeker?.cancel(); zoeker = nil }
    nonisolated static func mag(_ s: NWBrowser.State) -> Bool { if case let .waiting(f) = s, case let .dns(code) = f, code == -65570 { false } else { true } } // kDNSServiceErr_PolicyDenied
}

/// Zoekt Hue Bridges op je eigen netwerk. Er gaat niets naar het internet.
@MainActor final class HueZoeker {
    struct Vondst { let id: String, adres: String, model: String }
    private var zoeker: NWBrowser?, lijnen: [NWConnection] = []
    private(set) var mag = true // false = macOS laat Rec-licht niet op het netwerk

    func begin(_ gevonden: @escaping @MainActor (Vondst) -> Void) {
        stop()
        let z = NWBrowser(for: .bonjourWithTXTRecord(type: "_hue._tcp", domain: nil), using: NWParameters())
        z.stateUpdateHandler = { [weak self] s in
            let mag = Netmag.mag(s)
            MainActor.assumeIsolated { self?.mag = mag }
        }
        z.browseResultsChangedHandler = { [weak self] _, wat in
            for w in wat {
                switch w {
                case let .added(r), let .changed(old: _, new: r, flags: _): MainActor.assumeIsolated { self?.zoekAdres(r, gevonden) }
                default: break
                }
            }
        }
        z.start(queue: .main)
        zoeker = z
    }
    func stop() {
        zoeker?.cancel(); zoeker = nil
        lijnen.forEach { $0.cancel() }; lijnen = []
    }
    /// Bonjour geeft een naam. Het adres in cijfers zien we aan een verbinding die we even openen.
    private func zoekAdres(_ r: NWBrowser.Result, _ gevonden: @escaping @MainActor (Vondst) -> Void) {
        var id = "", model = ""
        if case let .bonjour(t) = r.metadata { id = t["bridgeid"]?.lowercased() ?? ""; model = t["modelid"] ?? "" }
        let p = NWParameters.tcp
        (p.defaultProtocolStack.internetProtocol as? NWProtocolIP.Options)?.version = .v4
        let c = NWConnection(to: r.endpoint, using: p)
        c.stateUpdateHandler = { s in
            switch s {
            case .ready:
                if case let .hostPort(h, poort)? = c.currentPath?.remoteEndpoint, case let .ipv4(a) = h {
                    let ip = String("\(a)".prefix { $0 != "%" }), n = poort.rawValue
                    MainActor.assumeIsolated { gevonden(Vondst(id: id, adres: n == 443 || n == 80 ? ip : "\(ip):\(n)", model: model)) }
                }
                c.cancel()
            case .failed: c.cancel()
            default: break
            }
        }
        c.start(queue: .main)
        lijnen.append(c)
    }
}
