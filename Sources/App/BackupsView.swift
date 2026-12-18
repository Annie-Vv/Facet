// SPDX-License-Identifier: GPL-3.0-only
//
//  BackupsView.swift
//  Unified center for the in-place system backups of the two remaining
//  tools: Call Recording Tones and Supervision Lock. Because backups
//  live inside their original system directories, they remain intact
//  and restorable even if Facet is deleted and reinstalled.
//

import SwiftUI

struct BackupsView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var tones: ToneModel

    @State private var refreshTick = UUID()

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return f
    }()

    private func formatDate(_ date: Date?) -> String? {
        guard let date else { return nil }
        return Self.dateFormatter.string(from: date)
    }

    private var hasAnyBackup: Bool {
        tones.hasBackup
    }

    var body: some View {
        List {
            if tones.hasBackup {
                Section(L("Call Recording Tones")) {
                    SystemBackupActionRow(
                        title: L("Restore original tones"),
                        subtitle: formatDate(tones.backupDate),
                        busy: tones.busy || tones.locked == true
                    ) {
                        Task { await tones.restore() }
                    }
                }
            }

            if !hasAnyBackup {
                Section {
                    VStack(spacing: 8) {
                        Image(systemName: "clock.arrow.circlepath")
                            .font(.system(size: 32, weight: .light))
                            .foregroundStyle(.secondary)
                        Text(L("No backups yet")).font(.headline)
                        Text(L("All backups are saved in-place inside the target system directories, so they can still be restored after reinstalling Facet."))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
                    .listRowBackground(Color.clear)
                }
            } else {
                Section {
                    EmptyView()
                } footer: {
                    Text(L("All backups are saved in-place inside the target system directories, so they can still be restored after reinstalling Facet."))
                }
            }
        }
        .id(refreshTick)
        .navigationTitle(L("Backups"))
        .task {
            await reloadAllInPlaceBackups()
        }
        .refreshable {
            await reloadAllInPlaceBackups()
        }
        .overlay {
            if let active = activeBusyState {
                BusyOverlay(title: active.title, log: active.log)
            }
        }
        .alert(Brand.name, isPresented: Binding(
            get: { activeAlertMessage != nil },
            set: { if !$0 { clearAllAlerts() } }
        )) {
            Button(L("OK")) {
                clearAllAlerts()
            }
        } message: {
            Text(activeAlertMessage ?? "")
        }
    }

    private var activeBusyState: (title: String, log: [String])? {
        if model.busy { return (model.busyTitle, model.log) }
        if tones.busy { return (tones.busyTitle, tones.log) }
        return nil
    }

    private var activeAlertMessage: String? {
        model.alertMessage ?? tones.alertMessage
    }

    private func clearAllAlerts() {
        model.alertMessage = nil
        tones.alertMessage = nil
        refreshTick = UUID()
    }

    private func reloadAllInPlaceBackups() async {
        await tones.refresh()
        refreshTick = UUID()
    }
}

private struct SystemBackupActionRow: View {
    let title: String
    let subtitle: String?
    let busy: Bool
    let onConfirm: () -> Void
    @State private var confirm = false

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "arrow.uturn.backward")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.primary)
                .frame(width: 30, height: 30)
                .facetGlassSurface(cornerRadius: 8)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline)
                    .foregroundStyle(.primary)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            Button(L("Restore")) {
                confirm = true
            }
            .font(.footnote.weight(.medium))
            .facetGlassButton()
            .controlSize(.small)
            .disabled(busy)
            .confirmationDialog(title, isPresented: $confirm, titleVisibility: .visible) {
                Button(L("Restore"), action: onConfirm)
                Button(L("Cancel"), role: .cancel) {}
            }
        }
        .padding(.vertical, 2)
    }
}
