// SPDX-License-Identifier: GPL-3.0-only
//
//  ConfigurationProfilesTool.swift
//  Supervision Lock — premium tech redesign:
//
//    Deep-space background with cyan / indigo glow, a status pill,
//    a glowing shield hero with a lock badge, a live system-status
//    strip, and two glass action cards with gradient borders.
//
//    ┌──────────────────────────────────────┐
//    │  ( ● iOS 26.4 · 已逃逸 · handle 21 ) │  status pill
//    │                              ( 🔒 )  │  top-right lock
//    │           ( 🛡 + 🔒 )                │  shield hero
//    │         YALO 专用                     │
//    │      S U P E R V I S I O N  L O C K   │
//    │  ┌──────┬──────────┬──────────────┐  │
//    │  │ iOS  │ 逃逸状态 │  配置文件     │  │  status strip
//    │  └──────┴──────────┴──────────────┘  │
//    │  ┌──────────────────────────────┐    │
//    │  │ 📁  监管路径              ›  │    │  browse / read & write
//    │  └──────────────────────────────┘    │
//    │  ┌──────────────────────────────┐    │
//    │  │ 🗑  删除监管              ›  │    │  delete contents (dir kept)
//    │  └──────────────────────────────┘    │
//    │   ⚠  warning note …                  │
//    └──────────────────────────────────────┘
//
//  Unlocking = Hotd0g.connect() + grant(profilesPath). The handle shown
//  after unlocking is the sandbox-extension handle the shim consumed for
//  the grant (TrollStore / token-covered builds have none, so they show
//  just "已逃逸"). The page opens locked until the top-right lock is
//  tapped; tapping a card while locked tries to unlock first.
//
//  Deletion is permanent: no backup is made and nothing can be
//  restored by this app. After deletion, the user must manually go
//  into the phone's Settings to restore all settings and re-enroll
//  supervision.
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
    @State private var itemsLoaded = false

    /// Accent follows the lock state: amber while locked, cyan once escaped.
    private var accent: Color {
        model.isUnlocked ? Color(red: 0.15, green: 0.85, blue: 0.95) : Color(red: 1.0, green: 0.62, blue: 0.15)
    }

    var body: some View {
        ZStack {
            // Deep-space background: near-black base, cyan glow top,
            // indigo glow bottom, and a faint diagonal sheen.
            Color(red: 0.015, green: 0.02, blue: 0.05).ignoresSafeArea()
            Circle()
                .fill(Color(red: 0.05, green: 0.45, blue: 0.75).opacity(0.28))
                .frame(width: 340, height: 340)
                .blur(radius: 90)
                .offset(x: 120, y: -320)
            Circle()
                .fill(Color(red: 0.35, green: 0.2, blue: 0.75).opacity(0.22))
                .frame(width: 300, height: 300)
                .blur(radius: 90)
                .offset(x: -140, y: 330)
            LinearGradient(
                colors: [.white.opacity(0.05), .clear],
                startPoint: .topLeading, endPoint: .center
            )
            .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 20) {
                    // Status pill: live escape state.
                    HStack(spacing: 7) {
                        Circle()
                            .fill(accent)
                            .frame(width: 7, height: 7)
                            .shadow(color: accent, radius: 6)
                        Text(model.statusLine)
                            .font(.system(size: 13, weight: .medium, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.85))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(.white.opacity(0.07), in: Capsule())
                    .overlay(Capsule().stroke(.white.opacity(0.12), lineWidth: 1))
                    .padding(.top, 18)

                    // Shield hero with a glowing ring and a lock badge.
                    ZStack {
                        Circle()
                            .stroke(
                                LinearGradient(
                                    colors: [accent.opacity(0.9), accent.opacity(0.08)],
                                    startPoint: .topLeading, endPoint: .bottomTrailing
                                ),
                                lineWidth: 1.5
                            )
                            .frame(width: 148, height: 148)
                        Circle()
                            .fill(
                                RadialGradient(
                                    colors: [accent.opacity(0.28), accent.opacity(0.04)],
                                    center: .center, startRadius: 10, endRadius: 74
                                )
                            )
                            .frame(width: 148, height: 148)
                        Image(systemName: "shield.fill")
                            .font(.system(size: 62, weight: .semibold))
                            .foregroundStyle(
                                LinearGradient(
                                    colors: [.white, accent.opacity(0.85)],
                                    startPoint: .top, endPoint: .bottom
                                )
                            )
                            .shadow(color: accent.opacity(0.7), radius: 18)
                        // Lock badge overlapping the shield's lower edge.
                        ZStack {
                            Circle()
                                .fill(Color(red: 0.06, green: 0.08, blue: 0.14))
                                .frame(width: 40, height: 40)
                            Circle()
                                .stroke(accent.opacity(0.6), lineWidth: 1)
                                .frame(width: 40, height: 40)
                            Image(systemName: model.isUnlocked ? "lock.open.fill" : "lock.fill")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(accent)
                        }
                        .offset(x: 46, y: 48)
                    }
                    .padding(.top, 6)

                    // Title + letterspaced subtitle.
                    VStack(spacing: 6) {
                        Text(verbatim: "YALO 专用")
                            .font(.system(size: 28, weight: .bold))
                            .tracking(1)
                            .foregroundStyle(.white)
                        Text(verbatim: "S U P E R V I S I O N   L O C K")
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundStyle(accent.opacity(0.9))
                    }

                    // Live system-status strip.
                    HStack(spacing: 0) {
                        StatusTile(label: L("iOS Version"), value: model.iosVersion)
                        Divider().background(.white.opacity(0.12)).padding(.vertical, 10)
                        StatusTile(
                            label: L("Escape Status"),
                            value: model.isUnlocked ? L("Escaped") : L("Not escaped")
                        )
                        Divider().background(.white.opacity(0.12)).padding(.vertical, 10)
                        StatusTile(
                            label: L("Profiles"),
                            value: itemsLoaded ? "\(model.items.count)" : "–"
                        )
                    }
                    .padding(.vertical, 12)
                    .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(.white.opacity(0.1), lineWidth: 1)
                    )
                    .padding(.horizontal, 20)

                    // The two glass action cards.
                    VStack(spacing: 14) {
                        NavigationLink {
                            ProfilesBrowseView()
                        } label: {
                            ProfileActionCard(
                                icon: "folder.fill",
                                iconGradient: [Color(red: 0.15, green: 0.5, blue: 1.0),
                                               Color(red: 0.1, green: 0.75, blue: 0.95)],
                                borderGradient: [Color(red: 0.3, green: 0.6, blue: 1.0).opacity(0.55),
                                                 Color(red: 0.3, green: 0.6, blue: 1.0).opacity(0.08)],
                                title: L("Supervised Path"),
                                subtitle: L("Browse / read & write ConfigurationProfiles")
                            )
                        }
                        .buttonStyle(.plain)
                        .simultaneousGesture(TapGesture().onEnded {
                            Task {
                                if await model.unlock() {
                                    await model.refresh()
                                    itemsLoaded = true
                                }
                            }
                        })

                        Button {
                            Task {
                                guard await model.unlock() else { return }
                                await model.refresh()
                                itemsLoaded = true
                                confirmClear = true
                            }
                        } label: {
                            ProfileActionCard(
                                icon: "trash.fill",
                                iconGradient: [Color(red: 0.95, green: 0.3, blue: 0.25),
                                               Color(red: 0.85, green: 0.15, blue: 0.45)],
                                borderGradient: [Color(red: 1.0, green: 0.35, blue: 0.3).opacity(0.55),
                                                 Color(red: 1.0, green: 0.35, blue: 0.3).opacity(0.08)],
                                title: L("Delete Supervision"),
                                subtitle: L("Delete all contents of the ConfigurationProfiles folder")
                            )
                        }
                        .buttonStyle(.plain)
                        .disabled(model.busy)
                    }
                    .padding(.horizontal, 20)

                    // Warning note, kept small so the two main cards stay dominant.
                    // Deletion is permanent: no backup is made and nothing
                    // can be restored by this app. After deletion, the user
                    // must manually go into the phone's Settings to restore
                    // all settings and re-enroll supervision.
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(.orange.opacity(0.9))
                            .padding(.top, 1)
                        Text(L("This removes installed configuration profiles (MDM, VPN, Wi-Fi, certificates and similar). This cannot be undone — no backup is made. After deletion, go to Settings to restore all settings and re-enroll supervision."))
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
                    Task {
                        if await model.unlock() {
                            await model.refresh()
                            itemsLoaded = true
                        }
                    }
                } label: {
                    ZStack {
                        Circle()
                            .fill(.white.opacity(0.1))
                            .frame(width: 44, height: 44)
                        Circle()
                            .stroke(accent.opacity(0.5), lineWidth: 1)
                            .frame(width: 44, height: 44)
                        if model.unlocking {
                            ProgressView()
                                .tint(.white)
                        } else if model.isUnlocked {
                            Image(systemName: "lock.open.fill")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(accent)
                        } else {
                            Image(systemName: "lock.fill")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(accent)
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
        .alert(L("Delete all contents of ConfigurationProfiles?"), isPresented: $confirmClear) {
            Button(L("Delete All"), role: .destructive) {
                Task {
                    await model.clearContents()
                    await model.refresh()
                    itemsLoaded = true
                }
            }
            Button(L("Cancel"), role: .cancel) {}
        } message: {
            // Deletion is permanent and cannot be undone. After deletion,
            // the user must manually go into the phone's Settings to
            // restore all settings and re-enroll supervision.
            Text(L("After deletion, you need to manually restore all settings and re-enroll supervision in Settings."))
        }
    }
}

/// One cell of the system-status strip.
private struct StatusTile: View {
    let label: String
    let value: String

    var body: some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.system(size: 15, weight: .semibold, design: .monospaced))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.white.opacity(0.5))
        }
        .frame(maxWidth: .infinity)
    }
}

/// One of the two big glass cards.
private struct ProfileActionCard: View {
    let icon: String
    let iconGradient: [Color]
    let borderGradient: [Color]
    let title: String
    let subtitle: String

    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: icon)
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 52, height: 52)
                .background(
                    LinearGradient(colors: iconGradient, startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                )
                .shadow(color: iconGradient.first?.opacity(0.45) ?? .clear, radius: 10, y: 4)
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
        .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(
                    LinearGradient(colors: borderGradient, startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 1
                )
        )
    }
}

/// Browse view opened by the "监管路径" card: the items currently
/// inside ConfigurationProfiles, with a refresh.
private struct ProfilesBrowseView: View {
    @EnvironmentObject private var model: ConfigurationProfilesModel

    var body: some View {
        ZStack {
            Color(red: 0.015, green: 0.02, blue: 0.05).ignoresSafeArea()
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
