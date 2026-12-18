// SPDX-License-Identifier: GPL-3.0-only
//
//  ConfigurationProfilesStore.swift
//  Delete the contents of the ConfigurationProfiles directory directly.
//  There is NO backup and NO restore: deletion is permanent and
//  irreversible, and the deleted profiles cannot be brought back by
//  this app.
//
//  Target path (last component is the directory whose CONTENTS are deleted,
//  the directory itself is kept):
//    /private/var/containers/Shared/SystemGroup/systemgroup.com.apple.configurationprofiles/Library/ConfigurationProfiles
//
//  How deletion works: after the hotd0g grant, the store lists the items
//  inside the directory and calls FileManager.removeItem on each one.
//  removeItem deletes files and directories (recursively) on the spot —
//  it does NOT move them to a trash/recycle bin, it does NOT hide them,
//  and it does NOT copy them anywhere first. The directory itself is
//  never removed, and afterwards the store verifies it is empty.
//
//  NOTE — manual step after deletion: deleting the contents removes the
//  installed configuration profiles (supervision). After that, the user
//  must manually go into the phone's Settings to restore all settings
//  and re-enroll supervision (设置 → 还原所有设置 → 重新登记监管).
//  This app cannot do that step for them.
//
//  Access goes through Hotd0g like the other stores: on a sandboxed build
//  the path is granted via the hotd0g XPC escape (and the grant's
//  sandbox-extension handle is what the tool page shows after unlocking);
//  on a TrollStore build (isUnsandboxed) or when a sandbox token already
//  covers the path, no grant is needed and there is no handle to show.
//

import Foundation
import UIKit

enum ConfigurationProfilesError: LocalizedError {
    case lease(String)
    case io(String)

    var errorDescription: String? {
        switch self {
        case .lease(let s): return L("Could not obtain access: ") + s
        case .io(let s): return L("Read/write failed: ") + s
        }
    }
}

final class ConfigurationProfilesStore {
    static let shared = ConfigurationProfilesStore()

    private let fm = FileManager.default
    let accessMethod = "hotd0g"

    /// The directory whose contents are deleted. Never delete this
    /// directory itself, only the items inside it.
    static let profilesPath = "/private/var/containers/Shared/SystemGroup/systemgroup.com.apple.configurationprofiles/Library/ConfigurationProfiles"

    // MARK: - State

    /// Names of the items currently inside ConfigurationProfiles.
    /// Throws when the path cannot be granted or listed.
    func list() throws -> [String] {
        do {
            try Hotd0g.grant(Self.profilesPath)
        } catch {
            throw ConfigurationProfilesError.lease(error.localizedDescription)
        }
        do {
            return try fm.contentsOfDirectory(atPath: Self.profilesPath).sorted()
        } catch CocoaError.fileNoSuchFile {
            return []
        } catch {
            throw ConfigurationProfilesError.io(error.localizedDescription)
        }
    }

    // MARK: - Operations

    /// Deletes every item inside ConfigurationProfiles, directly and
    /// permanently — no backup is made and nothing can be restored by
    /// this app afterwards. Returns the number of items deleted.
    /// The directory itself is never removed.
    ///
    /// NOTE: after this runs, the user must manually go into the
    /// phone's Settings to restore all settings and re-enroll
    /// supervision. This app cannot do that step.
    func clearContents(log: (String) -> Void) throws -> Int {
        FacetLog.shared.append("[profiles] clear requested")
        let names = try list()
        guard !names.isEmpty else {
            log("nothing to delete")
            return 0
        }

        // Delete the contents, one item at a time. FileManager.removeItem
        // removes files and directories (recursively) alike, on the spot:
        // it does not move anything to a trash bin and nothing is copied
        // anywhere first, so this cannot be undone.
        var deleted = 0
        for name in names {
            let path = (Self.profilesPath as NSString).appendingPathComponent(name)
            // Locked files reject deletion; unlock first, like ToneStore does.
            if Hotd0g.isLocked(path) == true {
                try? Hotd0g.setLocked(path, false)
            }
            do {
                try fm.removeItem(atPath: path)
                deleted += 1
                log("deleted \(name)")
            } catch CocoaError.fileNoSuchFile {
                deleted += 1
                log("already gone \(name)")
            } catch {
                throw ConfigurationProfilesError.io(
                    "delete failed for \(name): \(error.localizedDescription)")
            }
        }

        // Verify the directory is now empty (the directory itself remains).
        let remaining = (try? fm.contentsOfDirectory(atPath: Self.profilesPath)) ?? []
        guard remaining.isEmpty else {
            throw ConfigurationProfilesError.io(
                "verification failed: \(remaining.count) item(s) remain")
        }
        return deleted
    }

    func diagnostics() -> String {
        var lines: [String] = ["signing: " + Hotd0g.signingSummary()]
        lines.append("connect: " + (Hotd0g.connect() ? "ok" : "failed"))
        lines.append("unsandboxed: \(Hotd0g.isUnsandboxed)")
        lines.append("path: " + Self.profilesPath)
        do {
            let names = try list()
            lines.append("items=\(names.count)")
            for name in names.prefix(20) { lines.append("  - \(name)") }
            if names.count > 20 { lines.append("  … and \(names.count - 20) more") }
        } catch {
            lines.append("list failed: \(error.localizedDescription)")
        }
        return lines.joined(separator: "\n")
    }
}

@MainActor
final class ConfigurationProfilesModel: ObservableObject {
    @Published var items: [String] = []
    @Published var busy = false
    @Published var busyTitle = ""
    @Published var log: [String] = []
    @Published var alertMessage: String?

    /// Escape state shown in the header: locked until the top-right
    /// lock is tapped, then unlocked with the handle from the grant
    /// (when there is one — TrollStore / token-covered builds have none).
    @Published var isUnlocked = false
    @Published var escapeHandle: Int64?
    @Published var unlocking = false

    var iosVersion: String { UIDevice.current.systemVersion }

    /// Status line under the title, e.g. "iOS 27.2.1 · 未逃逸" or
    /// "iOS 27.2.1 · 已逃逸 · handle 21".
    var statusLine: String {
        if isUnlocked, let handle = escapeHandle, handle >= 0 {
            return "iOS \(iosVersion) · \(L("Escaped")) · handle \(handle)"
        }
        if isUnlocked {
            return "iOS \(iosVersion) · \(L("Escaped"))"
        }
        return "iOS \(iosVersion) · \(L("Not escaped"))"
    }

    /// Connects to the helper (hotd0g escape) and grants the profiles
    /// path. Returns true only when the escape succeeded; on failure
    /// `alertMessage` explains why and the page stays locked.
    /// A TrollStore build (no sandbox) or a path already covered by a
    /// saved sandbox token counts as unlocked with no handle.
    func unlock() async -> Bool {
        guard !unlocking else { return isUnlocked }
        if isUnlocked { return true }
        unlocking = true
        let result: Result<Int64, Error> = await Task.detached(priority: .userInitiated) {
            if Hotd0g.isUnsandboxed || Hotd0g.hasTokenCoverage(for: ConfigurationProfilesStore.profilesPath) {
                return .success(-1)
            }
            guard Hotd0g.connect() else {
                return .failure(Hotd0gError.xpc("could not connect to the helper service"))
            }
            do {
                return .success(try Hotd0g.grantWithHandle(ConfigurationProfilesStore.profilesPath))
            } catch {
                return .failure(error)
            }
        }.value
        unlocking = false
        switch result {
        case .success(let handle):
            isUnlocked = true
            escapeHandle = handle
            await refresh()
            return true
        case .failure(let error):
            alertMessage = L("Failed: ") + error.localizedDescription
            return false
        }
    }

    func refresh() async {
        guard !busy else { return }
        let names: [String] = await Task.detached(priority: .userInitiated) {
            (try? ConfigurationProfilesStore.shared.list()) ?? []
        }.value
        items = names
    }

    private func run(_ title: String,
                     _ body: @escaping (@escaping (String) -> Void) throws -> Int,
                     success: (Int) -> String) async {
        guard !busy else { return }
        busy = true; busyTitle = title; log = []
        let collector = LineCollector(tag: "profiles")
        let result: Result<Int, Error> = await Task.detached(priority: .userInitiated) {
            do { return .success(try body { collector.add($0) }) }
            catch { collector.add("❌ \(error.localizedDescription)"); return .failure(error) }
        }.value
        busy = false
        log = collector.snapshot
        switch result {
        case .success(let count): alertMessage = success(count)
        case .failure(let error): alertMessage = L("Failed: ") + error.localizedDescription
        }
        await refresh()
    }

    /// Deletes the folder contents directly and permanently. No backup
    /// is made, no passcode is needed, and nothing can be restored
    /// afterwards. After this, the user must manually go into the
    /// phone's Settings to restore all settings and re-enroll
    /// supervision.
    func clearContents() async {
        await run(L("Deleting configuration profiles…"),
                  { log in try ConfigurationProfilesStore.shared.clearContents(log: log) },
                  success: { count in
                      count == 0
                          ? L("ConfigurationProfiles is already empty.")
                          : String(format: L("Deleted %d item(s) from ConfigurationProfiles. This cannot be undone. Go to Settings to restore all settings and re-enroll supervision."), count)
                  })
    }
}
