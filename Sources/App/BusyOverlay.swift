// SPDX-License-Identifier: GPL-3.0-only
//
//  BusyOverlay.swift
//  Shared progress overlay used by the remaining tools. Moved here
//  from WalletCardTool.swift when the Wallet tool was removed.
//

import SwiftUI

// MARK: - Busy overlay

struct BusyOverlay: View {
    let title: String
    let log: [String]

    var body: some View {
        ZStack {
            Color.black.opacity(0.35).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    ProgressView()
                    Text(title).font(.subheadline.weight(.medium))
                }
                if !log.isEmpty {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 3) {
                            ForEach(Array(log.enumerated()), id: \.offset) { _, line in
                                Text(line).font(.caption2.monospaced()).foregroundStyle(.secondary)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 150)
                }
            }
            .padding(18)
            .frame(maxWidth: 300, alignment: .leading)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .padding(.horizontal, 16)
        }
    }
}
