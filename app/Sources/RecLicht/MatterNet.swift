import CryptoKit
import Foundation
import Kern
import Matter
import Network
import Security

/// Onze eigen sleutel. Ze staat in een bestand dat enkel jij kan lezen: de sleutelhanger van macOS is er enkel voor apps met een betaald Apple-account.
private final class MatterSleutel: NSObject, MTRKeypair {
    private let geheim: P256.Signing.PrivateKey, open: SecKey
    init?(_ d: Data) {
        let soort = [kSecAttrKeyType: kSecAttrKeyTypeECSECPrimeRandom, kSecAttrKeyClass: kSecAttrKeyClassPublic, kSecAttrKeySizeInBits: 256] as [CFString: Any]
        guard let g = try? P256.Signing.PrivateKey(rawRepresentation: d), let o = SecKeyCreateWithData(g.publicKey.x963Representation as CFData, soort as CFDictionary, nil) else { return nil }
        geheim = g; open = o
    }
    func copyPublicKey() -> SecKey { open }
    func publicKey() -> Unmanaged<SecKey> { Unmanaged.passUnretained(open) } // zo vragen macOS 14 en het begin van 15 het
    func signMessageECDSA_RAW(_ m: Data) -> Data { (try? geheim.signature(for: m).rawRepresentation) ?? Data() }
}

/// Wat het Matter-kader wil onthouden tussen twee keer starten.
private final class MatterOpslag: NSObject, MTRStorage {
    private let bestand: URL, slot = NSLock()
    private var d: [String: Data], voorbij = false
    init(_ u: URL) { bestand = u; d = leesGeheim(u) ?? [:] }
    var leeg: Bool { slot.withLock { d.isEmpty } }
    func storageData(forKey k: String) -> Data? { slot.withLock { d[k] } }
    func setStorageData(_ v: Data, forKey k: String) -> Bool { slot.withLock { d[k] = v; return schrijf() } }
    func removeStorageData(forKey k: String) -> Bool { slot.withLock { d.removeValue(forKey: k) != nil && schrijf() } }
    func vergeet() { slot.withLock { voorbij = true } } // niets meer op schijf
    private func schrijf() -> Bool { voorbij || (try? bewaarGeheim(d, bestand)) != nil }
}

/// Eén antwoord, of geen antwoord binnen de tijd.
private final class Eenmaal<T: Sendable>: @unchecked Sendable {
    private let slot = NSLock()
    private var c: CheckedContinuation<T, Error>?
    init(_ c: CheckedContinuation<T, Error>) { self.c = c }
    func klaar(_ r: Result<T, Error>) { slot.withLock { let x = c; c = nil; return x }?.resume(with: r) }
}

/// Wat er in een koppelcode zit. Een getypte code noemt enkel het begin van het nummer van het toestel, een QR-code het hele nummer.
struct MatterLading {
    let pin: Int, nummer: Int, kort: Bool
    init?(_ code: String) {
        let l: MTRSetupPayload?
        if #available(macOS 14.6, *) { l = MTRSetupPayload(payload: code) } else { l = try? MTRSetupPayload(onboardingPayload: code) }
        guard let l else { return nil }
        pin = l.setupPasscode.intValue; nummer = l.discriminator.intValue; kort = l.hasShortDiscriminator
    }
    func past(_ n: Int) -> Bool { kort ? n >> 8 == nummer : n == nummer }
}

/// Een toestel dat op een koppelcode wacht, roept dat zelf op je netwerk, met zijn nummer erbij. Er gaat niets naar het internet.
@MainActor final class MatterZoeker {
    private var zoeker: NWBrowser?
    private let mag: @MainActor (Bool) -> Void // laat macOS ons op je netwerk?
    private(set) var nummers: Set<Int> = []
    init(_ mag: @escaping @MainActor (Bool) -> Void) { self.mag = mag }

    func begin() {
        guard zoeker == nil else { return }
        let z = NWBrowser(for: .bonjourWithTXTRecord(type: "_matterc._udp", domain: nil), using: NWParameters())
        z.stateUpdateHandler = { [weak self] s in
            let m = magOpNetwerk(s)
            MainActor.assumeIsolated { self?.mag(m) }
        }
        z.browseResultsChangedHandler = { [weak self] r, _ in
            var n: Set<Int> = []
            for x in r { if case let .bonjour(t) = x.metadata, t["CM"] != "0", let d = t["D"], let i = Int(d) { n.insert(i) } }
            MainActor.assumeIsolated { self?.nummers = n }
        }
        z.start(queue: .main)
        zoeker = z
    }
    func stop() { zoeker?.cancel(); zoeker = nil; nummers = [] }
}

/// Bedient lampen met het Matter-kader dat in macOS zelf zit. Rec-licht is dan een gewone Matter-bediener, naast de apps die je al gebruikt.
final class MatterBediener: NSObject, MatterLijn, MTRDeviceControllerDelegate, MTRDeviceAttestationDelegate, @unchecked Sendable {
    private let rij = DispatchQueue(label: "me.natrix.reclicht.matter"), bediener: MTRDeviceController, opslag: MatterOpslag
    private var wacht: Eenmaal<UInt64>?, nieuw: UInt64 = 0

    init(_ k: MatterKoppeling, opslag: URL) throws {
        guard let s = MatterSleutel(k.sleutel) else { throw MatterFout.geweigerd }
        let o = MatterOpslag(opslag), fabriek = MTRDeviceControllerFactory.sharedInstance()
        if fabriek.isRunning { fabriek.stop() }
        try fabriek.start(MTRDeviceControllerFactoryParams(storage: o))
        let p = MTRDeviceControllerStartupParams(ipk: k.ipk, fabricID: NSNumber(value: k.net), nocSigner: s)
        self.opslag = o
        p.vendorID = 0xFFF1 // het nummer voor wie geen officieel fabrikant is
        bediener = o.leeg ? try fabriek.createController(onNewFabric: p) : try (try? fabriek.createController(onExistingFabric: p)) ?? fabriek.createController(onNewFabric: p)
        super.init()
        bediener.setDeviceControllerDelegate(self, queue: rij)
    }
    func stop() { bediener.shutdown() }
    func vergeet() { opslag.vergeet() }

    // MARK: koppelen

    /// Koppelt een toestel dat op je netwerk op een code wacht. Het hele nummer moet erbij: anders zoekt het kader ook met Bluetooth,
    /// en daar hebben we de toelating niet voor. Het toestel zit toch al op je netwerk.
    func koppel(_ pin: Int, _ nummer: Int) async throws -> UInt64 {
        try await withCheckedThrowingContinuation { c in
            rij.async { [self] in
                let e = Eenmaal(c)
                guard wacht == nil else { e.klaar(.failure(MatterFout.stil)); return }
                wacht = e; nieuw = UInt64.random(in: 1...0xFFFF_FFEF_FFFF_FFFF)
                let id = nieuw, l = MTRSetupPayload(setupPasscode: NSNumber(value: pin), discriminator: NSNumber(value: nummer))
                l.discoveryCapabilities = .onNetwork
                do { try bediener.setupCommissioningSession(with: l, newNodeID: NSNumber(value: id)) } catch { klaar(.failure(error)) }
                rij.asyncAfter(deadline: .now() + 100) { [self] in if nieuw == id { stopNu() } }
            }
        }
    }
    func breekAf() { rij.async { [self] in stopNu() } }
    private func stopNu() {
        guard wacht != nil else { return }
        klaar(.failure(MatterFout.stil)) // eerst dit, want wat het kader daarna nog meldt, telt niet meer
        try? bediener.cancelCommissioning(forNodeID: NSNumber(value: nieuw))
    }
    private func klaar(_ r: Result<UInt64, Error>) { let w = wacht; wacht = nil; w?.klaar(r) }

    func controller(_ c: MTRDeviceController, statusUpdate s: MTRCommissioningStatus) { if s == .failed { klaar(.failure(MatterFout.stil)) } }
    func controller(_ c: MTRDeviceController, commissioningSessionEstablishmentDone fout: (any Error)?) {
        guard fout == nil else { klaar(.failure(MatterFout.stil)); return }
        let p = MTRCommissioningParameters()
        p.deviceAttestationDelegate = self
        p.failSafeTimeout = 120
        do { try c.commissionNode(withID: NSNumber(value: nieuw), commissioningParams: p) } catch { klaar(.failure(error)) }
    }
    func controller(_ c: MTRDeviceController, commissioningComplete fout: (any Error)?, nodeID: NSNumber?) { klaar(fout.map { .failure($0) } ?? .success(nodeID?.uint64Value ?? nieuw)) }
    /// Of het merk officieel erkend is, keek de app waar het toestel al in zit al na. Zelfgemaakte toestellen mogen ook.
    func deviceAttestationFailed(for c: MTRDeviceController, opaqueDeviceHandle h: UnsafeMutableRawPointer, error: any Error) { try? c.continueCommissioningDevice(h, ignoreAttestationFailure: true) }

    // MARK: het gesprek met een toestel

    private func binnen<T: Sendable>(_ s: Double, _ vraag: @escaping (Eenmaal<T>) -> Void) async throws -> T {
        try await withCheckedThrowingContinuation { c in
            let e = Eenmaal(c)
            rij.asyncAfter(deadline: .now() + s) { e.klaar(.failure(MatterFout.stil)) }
            vraag(e)
        }
    }
    private static func fout(_ f: any Error) -> MatterFout { (f as NSError).domain == MTRInteractionErrorDomain ? .geweigerd : .stil }
    private func toestel(_ t: UInt64) -> MTRBaseDevice { MTRBaseDevice(nodeID: NSNumber(value: t), controller: bediener) }

    func lees(_ t: UInt64, _ wat: [MatterVraag]) async throws -> MatterStaat {
        try await binnen(wat.contains { $0.punt == nil } ? 25 : 8) { [self] e in // een hele bridge lezen duurt langer
            toestel(t).readAttributePaths(wat.map { MTRAttributeRequestPath(endpointID: $0.punt.map { NSNumber(value: $0) }, clusterID: NSNumber(value: $0.groep), attributeID: nil) }, eventPaths: nil, params: nil, queue: rij) { r, f in
                print("praat lees \(wat.map { "\($0.punt ?? -1)/\($0.groep)" }) -> \(r?.count ?? -1) fout \(String(describing: f))")
                if wat.contains(where: { $0.punt == 2 && $0.groep == 6 }), let r { for w in r.prefix(3) { print("praat   ", w) } }
                guard let r else { e.klaar(.failure(f.map(Self.fout) ?? .stil)); return }
                var s: MatterStaat = [:]
                for w in r { if let p = w[MTRAttributePathKey] as? MTRAttributePath, let d = w[MTRDataKey] as? [String: Any] { s[MatterPlek(p.endpoint.intValue, p.cluster.intValue, p.attribute.intValue)] = MatterWaarde(d) } }
                e.klaar(.success(s))
            }
        }
    }
    func doe(_ t: UInt64, _ o: MatterOpdracht) async throws {
        let velden: [String: Any] = [MTRTypeKey: MTRStructureValueType, MTRValueKey: o.velden.enumerated().map { [MTRContextTagKey: NSNumber(value: $0.offset), MTRDataKey: [MTRTypeKey: MTRUnsignedIntegerValueType, MTRValueKey: NSNumber(value: $0.element)]] as [String: Any] }]
        let _: Bool = try await binnen(8) { [self] e in
            toestel(t).invokeCommand(withEndpointID: NSNumber(value: o.punt), clusterID: NSNumber(value: o.groep), commandID: NSNumber(value: o.nummer), commandFields: velden, timedInvokeTimeout: nil, queue: rij) { u, f in print("praat doe \(o) -> \(String(describing: u)) fout \(String(describing: f))"); e.klaar(f.map { .failure(Self.fout($0)) } ?? .success(true)) }
        }
    }
    /// Haalt Rec-licht weer uit het toestel. In je andere apps blijft het gewoon staan.
    func ontkoppel(_ t: UInt64) async {
        guard let n = try? await lees(t, [MatterVraag(0, 0x3E)])[MatterPlek(0, 0x3E, 5)]?.getal else { return }
        try? await doe(t, MatterOpdracht(0, 0x3E, 0x0A, [n]))
    }
}
