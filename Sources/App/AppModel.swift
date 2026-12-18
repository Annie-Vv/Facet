// SPDX-License-Identifier: GPL-3.0-only
//
//  AppModel.swift
//  Shared app state. Stripped to the two remaining tools (Call Recording
//  Tones and Supervision Lock): the Wallet scan/apply/restore logic and
//  the status-bar self-tests were removed with their tools.
//

import Foundation
import SwiftUI
import UIKit

final class LineCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var lines: [String] = []
    private let tag: String

    init(tag: String = "facet") { self.tag = tag }

    func add(_ line: String) {
        lock.lock(); lines.append(line); lock.unlock()
        NSLog("[Facet] %@", line)
        FacetLog.shared.append("[\(tag)] \(line)")
    }

    var snapshot: [String] {
        lock.lock(); defer { lock.unlock() }
        return lines
    }
}

@MainActor
final class AppModel: ObservableObject {
    @Published var errorText: String?
    @Published var alertMessage: String?
    @Published var log: [String] = []
    @Published var busy = false
    @Published var busyTitle = ""
    @Published var diagnostics = ""
    @Published var isRespringing = false

    /// Present the WebKit-based NeoSpring respring (ported from GestaltX).
    func respring() {
        guard !isRespringing else { return }
        FacetLog.shared.append("[springboard] respring requested (NeoSpring)")
        isRespringing = true
    }

    func bootstrap() async {
        Hotd0g.installLogger()
        FacetLog.shared.append("[app] Facet \(Brand.version) (\(Brand.build)) · iOS \(UIDevice.current.systemVersion) · \(UIDevice.current.model)")
        FacetLog.shared.append("[app] signing: " + Hotd0g.signingSummary())
        if Hotd0g.bundleMismatch() {
            FacetLog.shared.append("[app] the signature application-identifier belongs to another app; siriactionsd will refuse XPC (4097)")
            alertMessage = L("Signing / Bundle ID mismatch: the system helper rejected the XPC connection. Set the app's Bundle ID to match your certificate's App ID when signing, or install via SideStore / AltStore / LiveContainer / a wildcard certificate.")
        }
        if ProcessInfo.processInfo.environment["FACET_RESPRING"] != nil {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            respring()
        }
    }

    func runDiagnostics() async {
        guard !busy else { return }
        busy = true
        busyTitle = L("Running diagnostics…")
        let text = await Task.detached(priority: .userInitiated) {
            var parts: [String] = []
            parts.append("# Call Tones")
            parts.append(ToneStore.shared.diagnostics())
            parts.append("\n# Supervision Lock")
            parts.append(ConfigurationProfilesStore.shared.diagnostics())
            return parts.joined(separator: "\n")
        }.value
        diagnostics = text
        busy = false
    }
}
