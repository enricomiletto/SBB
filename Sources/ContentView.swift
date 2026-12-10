//
//  ContentView.swift
//  BeaconCarriage
//

import SwiftUI
import CoreBluetooth

struct ContentView: View {
    @StateObject private var scanner = BeaconScanner()

    private var nearest: Sighting? {
        scanner.sightings.first { !$0.matches.isEmpty }   // strongest *known* carriage
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    statusBar
                    if let n = nearest {
                        currentCard(n)
                    } else {
                        emptyCard
                    }
                    if scanner.sightings.count > 1 {
                        nearbyList
                    }
                    footer
                }
                .padding()
            }
            .navigationTitle("Which Carriage")
            .background(Color(.systemGroupedBackground))
        }
    }

    // MARK: Status

    private var statusBar: some View {
        HStack {
            Circle()
                .fill(scanner.state == .poweredOn ? .green : .orange)
                .frame(width: 10, height: 10)
            Text(statusText).font(.subheadline).foregroundStyle(.secondary)
            Spacer()
            if scanner.scanning { ProgressView().scaleEffect(0.8) }
        }
    }

    private var statusText: String {
        switch scanner.state {
        case .poweredOn:    return scanner.scanning ? "Scanning…" : "Ready"
        case .poweredOff:   return "Bluetooth is off"
        case .unauthorized: return "Bluetooth permission denied"
        case .unsupported:  return "BLE not supported"
        default:            return "Starting…"
        }
    }

    // MARK: Current carriage

    private func currentCard(_ s: Sighting) -> some View {
        let c = s.matches[0]
        return VStack(alignment: .leading, spacing: 10) {
            Text("YOU ARE IN").font(.caption).foregroundStyle(.secondary)
            Text("Carriage \(c.position)")
                .font(.system(size: 40, weight: .bold, design: .rounded))
            HStack(spacing: 8) {
                Text(c.line).font(.headline).padding(.horizontal, 10).padding(.vertical, 4)
                    .background(.tint, in: Capsule()).foregroundStyle(.white)
                Text("Train \(c.train) → \(c.destination)").font(.headline)
            }
            Divider()
            row("Vehicle type", c.type)
            row("EVN", s.prettyEVN)
            row("In-car code", s.suffix.isEmpty ? "—" : s.suffix)
            row("Signal", "\(s.rssi) dBm")
            if s.matches.count > 1 {
                let others = s.matches.dropFirst().map { "\($0.train) (pos \($0.position))" }.joined(separator: ", ")
                Text("Also appears in: \(others)")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    private var emptyCard: some View {
        VStack(spacing: 8) {
            Image(systemName: "dot.radiowaves.left.and.right")
                .font(.largeTitle).foregroundStyle(.secondary)
            Text("No known carriage nearby")
                .font(.headline)
            Text("Stand inside one of the 48 trains in the database and keep Bluetooth on.")
                .font(.subheadline).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    // MARK: Nearby

    private var nearbyList: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("NEARBY BEACONS").font(.caption).foregroundStyle(.secondary)
            ForEach(scanner.sightings) { s in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        if let c = s.matches.first {
                            Text("Car \(c.position) · Train \(c.train) \(c.line)").font(.subheadline.weight(.medium))
                            Text("\(c.type) · \(s.prettyEVN)").font(.caption).foregroundStyle(.secondary)
                        } else {
                            Text("Unknown carriage").font(.subheadline.weight(.medium))
                            Text("\(s.prettyEVN)\(s.suffix.isEmpty ? "" : " · \(s.suffix)")")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    signalBars(s.rssi)
                }
                .padding(.vertical, 6)
                Divider()
            }
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    private func signalBars(_ rssi: Int) -> some View {
        // -50 strong … -100 weak
        let level = max(0, min(4, (rssi + 100) / 12))
        return HStack(spacing: 2) {
            ForEach(0..<4) { i in
                RoundedRectangle(cornerRadius: 1)
                    .fill(i < level ? Color.accentColor : Color(.systemGray4))
                    .frame(width: 4, height: CGFloat(6 + i * 4))
            }
        }
    }

    private var footer: some View {
        Text("\(Database.shared.meta.trains) trains · \(Database.shared.meta.carriages) carriages loaded")
            .font(.caption2).foregroundStyle(.secondary)
    }

    private func row(_ k: String, _ v: String) -> some View {
        HStack { Text(k).foregroundStyle(.secondary); Spacer(); Text(v).fontWeight(.medium) }
            .font(.subheadline)
    }
}

#Preview { ContentView() }
