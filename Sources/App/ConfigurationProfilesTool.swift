// SPDX-License-Identifier: GPL-3.0-only
//
//  ConfigurationProfilesTool.swift
//  Dark glass style page for the ConfigurationProfiles tool:
//
//    ┌──────────────────────────────────────┐
//    │                              ( 🔒 )  │  top-right lock: tap to unlock
//    │           ( 🛡 )                     │
//    │         YALO 专用                     │
//    │   iOS 27.2.1 · 未逃逸 / 已逃逸 · handle 21
//    │  ┌──────────────────────────────┐    │
//    │  │ 📁  监管路径              ›  │    │  browse / read & write
//    │  └──────────────────────────────┘    │
//    │  ┌──────────────────────────────┐    │
//    │  │ 🗑  删除监管              ›  │    │  delete contents (dir kept)
//    │  └──────────────────────────────┘    │
//    │   /private/var/containers/Shared/…   │
//    └──────────────────────────────────────┘
//
//  Unlocking = Hotd0g.connect() + grant(profilesPath). The handle shown
//  after unlocking is the sandbox-extension handle the shim consumed for
//  the grant (TrollStore / token-covered builds have none, so they show
//  just "已逃逸"). The page opens locked, exactly like the reference
//  screenshot, until the top-right lock is tapped; tapping a card while
//  locked tries to unlock first.
//
//  NOTE: the title uses Text(verbatim:) on purpose. Text("…") treats a
//  string literal as a LocalizedStringKey, so a Chinese title that has
//  no entry in Localizable.strings may not render; verbatim writes the
//  characters straight into the binary.
//

import SwiftUI

struct ConfigurationProfilesTool: View {
    @EnvironmentObject private var model: ConfigurationProfilesModel
    @State private var confirmClear = false
    @State private var showRestorePasscode = false
    @State private var restorePasscode = ""
    @State private var showDeletePasscode = false
    @State private var deletePasscode = ""

    var body: some View {
        ZStack {
            // Dark blurred-wallpaper style background.
            LinearGradient(
                colors: [Color(red: 0.05, green: 0.07, blue: 0.13),
                         Color(red: 0.02, green: 0.03, blue: 0.06)],
                startPoint: .top, endPoint: .bottom
            )
            .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 22) {
                    // Shield header.
                    VStack(spacing: 14) {
                        ZStack {
                            Circle()
                                .fill(
                                    LinearGradient(
                                        colors: [Color(red: 0.16, green: 0.42, blue: 0.62),
                                                 Color(red: 0.08, green: 0.22, blue: 0.42)],
                                        startPoint: .topLeading, endPoint: .bottomTrailing
                                    )
                                )
                                .frame(width: 96, height: 96)
                            Image(systemName: "lock.shield.fill")
                                .font(.system(size: 40, weight: .semibold))
                                .foregroundStyle(.cyan)
                        }
                        Text(verbatim: "YALO 专用")
                            .font(.title2.weight(.bold))
                            .foregroundStyle(.white)
                        Text(model.statusLine)
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.75))
                    }
                    .padding(.top, 28)

                    // The two big cards.
                    VStack(spacing: 14) {
                        NavigationLink {
                            ProfilesBrowseView()
                        } label: {
                            ProfileActionCard(
                                icon: "folder.fill",
                                iconTint: Color(red: 0.25, green: 0.55, blue: 0.95),
                                title: L("Supervised Path"),
                                subtitle: L("Browse / read & write ConfigurationProfiles")
                            )
                        }
                        .buttonStyle(.plain)
                        .simultaneousGesture(TapGesture().onEnded {
                            Task { _ = await model.unlock() }
                        })

                        Button {
                            Task {
                                guard await model.unlock() else { return }
                                confirmClear = true
                            }
                        } label: {
                            ProfileActionCard(
                                icon: "trash.fill",
                                iconTint: Color(red: 0.85, green: 0.25, blue: 0.22),
                                title: L("Delete Supervision"),
                                subtitle: L("Delete all contents of the ConfigurationProfiles folder")
                            )
                        }
                        .buttonStyle(.plain)
                        .disabled(model.busy)
                    }
                    .padding(.horizontal, 20)

                    // Backup / restore, kept small so the two main cards stay dominant.
                    VStack(spacing: 10) {
                        HStack(spacing: 8) {
                            Image(systemName: model.hasBackup ? "checkmark.circle.fill" : "circle.dashed")
                                .foregroundStyle(model.hasBackup ? .green : .secondary)
                            Text(model.hasBackup ? L("Backup available") : L("No configuration profiles backup is available."))
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.7))
                            Spacer()
                            Button(L("Restore Backup & Re-enroll Supervision")) {
                                showRestorePasscode = true
                            }
                            .font(.caption.weight(.semibold))
                            .disabled(model.busy || !model.hasBackup)
                        }
                        Text(L("This removes installed configuration profiles (MDM, VPN, Wi-Fi, certificates and similar). A backup is saved to Documents/Facet/ProfileBackups/ before anything is deleted, and you may need to restart the device for the change to take effect."))
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.55))
                    }
                    .padding(.horizontal, 24)

                    // The full system path is deliberately not shown here.
                    Spacer().frame(height: 8)
                }
            }
        }
        .preferredColorScheme(.dark)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Task { _ = await model.unlock() }
                } label: {
                    ZStack {
                        Circle()
                            .fill(.white.opacity(0.16))
                            .frame(width: 44, height: 44)
                        if model.unlocking {
                            ProgressView()
                                .tint(.white)
                        } else if model.isUnlocked {
                            Image(systemName: "lock.open.fill")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(.cyan)
                        } else {
                            Image(systemName: "lock.fill")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(.orange)
                        }
                    }
                }
                .disabled(model.unlocking)
                .accessibilityLabel(model.isUnlocked ? L("Escaped") : L("Not escaped"))
            }
        }
        // No auto-unlock on appear: the page opens locked, exactly like
        // the reference screenshot, until the top-right lock is tapped.
        .overlay { if model.busy { BusyOverlay(title: model.busyTitle, log: model.log) } }
        .animation(.easeInOut(duration: 0.18), value: model.busy)
        .alert(Brand.name, isPresented: Binding(
            get: { model.alertMessage != nil },
            set: { if !$0 { model.alertMessage = nil } }
        )) {
            Button(L("OK")) { model.alertMessage = nil }
        } message: {
            Text(model.alertMessage ?? "")
        }
        .alert(L("Enter restore passcode"), isPresented: $showRestorePasscode) {
            SecureField(L("Passcode"), text: $restorePasscode)
            Button(L("Restore")) {
                let code = restorePasscode
                restorePasscode = ""
                Task { await model.restoreWithPasscode(code) }
            }
            Button(L("Cancel"), role: .cancel) {
                restorePasscode = ""
            }
        } message: {
            Text(L("Restoring the backup puts the deleted profiles back and re-enrolls supervision."))
        }
        .alert(L("Delete all contents of ConfigurationProfiles?"), isPresented: $confirmClear) {
            Button(L("Delete All"), role: .destructive) {
                showDeletePasscode = true
            }
            Button(L("Cancel"), role: .cancel) {}
        } message: {
            Text(L("After deletion, all settings will be restored automatically and supervision re-enrolled. No need to do it manually in Settings."))
        }
        .alert(L("Enter passcode to delete"), isPresented: $showDeletePasscode) {
            SecureField(L("Passcode"), text: $deletePasscode)
            Button(L("Delete All"), role: .destructive) {
                let code = deletePasscode
                deletePasscode = ""
                Task { await model.deleteAndRestore(withPasscode: code) }
            }
            Button(L("Cancel"), role: .cancel) {
                deletePasscode = ""
            }
        } message: {
            Text(L("The backup is saved first, then the profiles are deleted and automatically restored."))
        }
    }
}

/// One of the two big rounded cards in the reference screenshots.
private struct ProfileActionCard: View {
    let icon: String
    let iconTint: Color
    let title: String
    let subtitle: String

    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: icon)
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 52, height: 52)
                .background(iconTint.opacity(0.85), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(.white)
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.65))
                    .lineLimit(2)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white.opacity(0.5))
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(.white.opacity(0.14), lineWidth: 1)
        )
    }
}

/// Browse view opened by the "监管路径" card: the items currently
/// inside ConfigurationProfiles, with a refresh.
private struct ProfilesBrowseView: View {
    @EnvironmentObject private var model: ConfigurationProfilesModel

    var body: some View {
        ZStack {
            Color(red: 0.02, green: 0.03, blue: 0.06).ignoresSafeArea()
            if model.items.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "folder")
                        .font(.largeTitle)
                        .foregroundStyle(.white.opacity(0.4))
                    Text(L("ConfigurationProfiles is empty"))
                        .foregroundStyle(.white.opacity(0.7))
                    Text(model.statusLine)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.5))
                }
            } else {
                List {
                    Section {
                        ForEach(model.items, id: \.self) { name in
                            Text(name)
                                .font(.subheadline.monospaced())
                                .foregroundStyle(.white)
                                .lineLimit(1)
                        }
                    } header: {
                        Text(String(format: L("%d item(s) inside ConfigurationProfiles"), model.items.count))
                            .foregroundStyle(.white.opacity(0.6))
                    }
                }
                .scrollContentBackground(.hidden)
            }
        }
        .preferredColorScheme(.dark)
        .navigationTitle(L("Supervised Path"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Task { await model.refresh() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .disabled(model.busy)
            }
        }
        .task {
            if await model.unlock() { await model.refresh() }
        }
        .refreshable { await model.refresh() }
    }
}
