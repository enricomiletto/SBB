//
//  BeaconCarriageApp.swift
//  BeaconCarriage
//
//  Scans for the SBB on-board Eddystone-UID beacons, decodes the carriage's
//  12-digit EVN out of the advertisement, and matches it against a bundled
//  database of trains to tell you which carriage of which train you are in.
//  The nearest beacon (strongest RSSI) is treated as "your" carriage.
//

import SwiftUI
import CoreBluetooth

// MARK: - Model

struct Carriage: Codable, Identifiable {
    let evnDigits: String
    let evn: String
    let type: String          // typeCodeName, e.g. "ADt1(502)"
    let position: Int
    let train: Int
    let line: String
    let destination: String
    var id: String { "\(train)-\(position)-\(evnDigits)" }
}

/// Decodes a single carriage but never throws: a malformed row becomes nil
/// instead of failing the whole file.
private struct LossyCarriage: Codable {
    let value: Carriage?
    init(from decoder: Decoder) throws { value = try? Carriage(from: decoder) }
}

/// What the on-disk trains.json is read as. Only `carriages` is required;
/// `meta` is ignored on purpose so the file's meta shape can vary freely.
private struct RawDB: Codable {
    let carriages: [LossyCarriage]
}

/// Loads trains.json from the bundle and indexes carriages by their 12-digit EVN.
final class Database {
    static let shared = Database()

    struct Meta { let source: String; let trains: Int; let carriages: Int }
    let meta: Meta
    private let byEVN: [String: [Carriage]]

    private init() {
        guard let url = Bundle.main.url(forResource: "trains", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(RawDB.self, from: data) else {
            self.meta = Meta(source: "missing or invalid trains.json", trains: 0, carriages: 0)
            self.byEVN = [:]
            return
        }
        let carriages = decoded.carriages.compactMap { $0.value }
        var idx: [String: [Carriage]] = [:]
        for c in carriages { idx[c.evnDigits, default: []].append(c) }
        self.byEVN = idx
        // Counts are computed from the data, not trusted from the file's meta.
        self.meta = Meta(source: "bundled",
                         trains: Set(carriages.map { $0.train }).count,
                         carriages: carriages.count)
    }

    /// All candidate carriages for a 12-digit EVN (usually one; several if the
    /// same vehicle appears in more than one of the bundled workings).
    func lookup(evnDigits: String) -> [Carriage] { byEVN[evnDigits] ?? [] }
}

// MARK: - Detected beacon

struct Sighting: Identifiable {
    let evnDigits: String      // 12-digit carriage EVN from the beacon
    let suffix: String         // in-car position code, e.g. "D53"
    var rssi: Int
    var lastSeen: Date
    let matches: [Carriage]    // DB hits (may be empty = unknown carriage)
    var id: String { evnDigits + "|" + suffix }

    var prettyEVN: String {
        guard evnDigits.count == 12 else { return evnDigits }
        let d = Array(evnDigits)
        return "\(String(d[0...1])) \(String(d[2...3])) \(d[4]) \(String(d[5...7])) \(String(d[8...10]))-\(d[11])"
    }
}

// MARK: - Scanner

final class BeaconScanner: NSObject, ObservableObject, CBCentralManagerDelegate {
    @Published var sightings: [Sighting] = []        // sorted strongest-first
    @Published var state: CBManagerState = .unknown
    @Published var scanning = false

    private var central: CBCentralManager!
    private var store: [String: Sighting] = [:]
    private let feaa = CBUUID(string: "FEAA")
    private var pruneTimer: Timer?

    override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: nil)
        pruneTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.pruneAndPublish()
        }
    }

    func centralManagerDidUpdateState(_ c: CBCentralManager) {
        state = c.state
        if c.state == .poweredOn { startScan() } else { scanning = false }
    }

    func startScan() {
        guard central.state == .poweredOn else { return }
        central.scanForPeripherals(withServices: nil,
                                   options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
        scanning = true
    }

    func centralManager(_ c: CBCentralManager, didDiscover p: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        guard let svc = advertisementData[CBAdvertisementDataServiceDataKey] as? [CBUUID: Data],
              let data = svc[feaa], data.count >= 3 else { return }
        guard let parsed = Self.parseEddystone(data) else { return }
        let matches = Database.shared.lookup(evnDigits: parsed.evn)
        let s = Sighting(evnDigits: parsed.evn, suffix: parsed.suffix,
                         rssi: RSSI.intValue, lastSeen: Date(), matches: matches)
        store[s.id] = s
    }

    /// Decode an Eddystone-UID frame into (12-digit EVN, position-code suffix).
    static func parseEddystone(_ data: Data) -> (evn: String, suffix: String)? {
        let bytes = [UInt8](data)
        guard bytes.first == 0x00 else { return nil }      // UID frame only
        let idBytes = bytes.dropFirst(2)                   // skip frame-type + tx-power
        let ascii = idBytes.compactMap { (b: UInt8) -> Character? in
            (b >= 0x20 && b < 0x7f) ? Character(UnicodeScalar(b)) : nil
        }
        let s = String(ascii)                               // e.g. "948515020063D53"
        let evn = String(s.prefix { $0.isNumber })
        guard evn.count >= 12 else { return nil }
        let evn12 = String(evn.prefix(12))
        let suffix = String(s.dropFirst(evn12.count))
        return (evn12, suffix)
    }

    private func pruneAndPublish() {
        let cutoff = Date().addingTimeInterval(-8)
        store = store.filter { $0.value.lastSeen > cutoff }
        sightings = store.values.sorted { $0.rssi > $1.rssi }
    }
}

// MARK: - App

@main
struct BeaconCarriageApp: App {
    var body: some Scene { WindowGroup { ContentView() } }
}
