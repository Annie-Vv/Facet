// SPDX-License-Identifier: GPL-3.0-only
//
//  FacetApp.swift
//

import SwiftUI

@main
struct FacetApp: App {
    @StateObject private var model = AppModel()
    @StateObject private var tones = ToneModel()
    @StateObject private var profiles = ConfigurationProfilesModel()

    init() {
        Hotd0g.consumeSavedTokens()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .environmentObject(tones)
                .environmentObject(profiles)
        }
    }
}
