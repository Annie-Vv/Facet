// SPDX-License-Identifier: GPL-3.0-only
//
//  ConfigurationProfilesStore.swift
//  Delete the contents of the ConfigurationProfiles directory, with a
//  backup first so the profiles can be restored.
//
//  Target path (last component is the directory whose CONTENTS are deleted,
//  the directory itself is kept):
//    /private/var/containers/Shared/SystemGroup/systemgroup.com.apple.configurationprofiles/Library/ConfigurationProfiles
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
    case missingBackup

    var errorDescription: String? {
        switch self {
        case .lease(let s): return L("Could not obtain access: ") + s
        case .io(let s): return L("Read/write failed: ") + s
        case .missingBackup: return L("No configuration profiles backup is available.")
        }
    }
}

final class ConfigurationProfilesStore {
    static let shared = ConfigurationProfilesStore()

    /// Passcode required to restore a backup (puts the deleted profiles
    /// back and re-enrolls supervision). Kept as a plain constant in
    /// this build by design; anyone with the source can read it, so it
    /// is a casual gate, not real security.
    static let restorePasscode = "YALONB"

    private let fm = FileManager.default
    let accessMethod = "hotd0g"

    /// The directory whose contents are deleted. Never delete this
    /// directory itself, only the items inside it.
    static let profilesPath = "/private/var/containers/Shared/SystemGroup/systemgroup.com.apple.configurationprofiles/Library/ConfigurationProfiles"

    private var backupRoot: URL {
        fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Facet/ProfileBackups", isDirectory: true)
    }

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

    var hasBackup: Bool {
        guard let dirs = try? fm.contentsOfDirectory(
            at: backupRoot, includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]) else { return false }
        return !dirs.isEmpty
    }

    var backupDate: Date? {
        guard let dir = latestBackupDir() else { return nil }
        return (try? dir.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? nil
    }

    private func latestBackupDir() -> URL? {
        guard let dirs = try? fm.contentsOfDirectory(
            at: backupRoot, includingPropertiesForKeys: [.creationDateKey],
            options: [.skipsHiddenFiles]) else { return nil }
        return dirs.sorted {
            let d0 = (try? $0.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
            let d1 = (try? $1.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
            return d0 > d1
        }.first
    }

    // MARK: - Operations

    /// Backs up every item, then deletes every item inside
    /// ConfigurationProfiles. Returns the number of items deleted.
    /// The directory itself is never removed.
    func clearContents(log: (String) -> Void) throws -> Int {
        FacetLog.shared.append("[profiles] clear requested")
        let names = try list()
        guard !names.isEmpty else {
            log("nothing to delete")
            return 0
        }

        // Backup first, into a timestamped folder, so this is reversible.
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd-HHmmss"
        let backupDir = backupRoot.appendingPathComponent(
            formatter.string(from: Date()), isDirectory: true)
        try fm.createDirectory(at: backupDir, withIntermediateDirectories: true)
        for name in names {
            let src = (Self.profilesPath as NSString).appendingPathComponent(name)
            let dest = backupDir.appendingPathComponent(name)
            do {
                try fm.copyItem(atPath: src, toPath: dest.path)
                log("backed up \(name)")
            } catch {
                // A backup failure must not silently lose data: stop before deleting.
                throw ConfigurationProfilesError.io(
                    "backup failed for \(name): \(error.localizedDescription)")
            }
        }

        // Delete the contents, one item at a time. FileManager.removeItem
        // removes files and directories (recursively) alike.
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

    /// Restores the most recent backup back into ConfigurationProfiles.
    func restore(log: (String) -> Void) throws -> Int {
        FacetLog.shared.append("[profiles] restore requested")
        guard let backupDir = latestBackupDir() else {
            throw ConfigurationProfilesError.missingBackup
        }
        let names = (try? fm.contentsOfDirectory(atPath: backupDir.path)) ?? []
        guard !names.isEmpty else { throw ConfigurationProfilesError.missingBackup }
        try Hotd0g.grant(Self.profilesPath)
        var restored = 0
        for name in names {
            let src = backupDir.appendingPathComponent(name).path
            let dest = (Self.profilesPath as NSString).appendingPathComponent(name)
            if fm.fileExists(atPath: dest) {
                try fm.removeItem(atPath: dest)
            }
            try fm.copyItem(atPath: src, toPath: dest)
            restored += 1
            log("restored \(name)")
        }
        return restored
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
        lines.append("backup=\(hasBackup)")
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

    var hasBackup: Bool { ConfigurationProfilesStore.shared.hasBackup }
    var backupDate: Date? { ConfigurationProfilesStore.shared.backupDate }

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

    func clearContents() async {
        await run(L("Deleting configuration profiles…"),
                  { log in try ConfigurationProfilesStore.shared.clearContents(log: log) },
                  success: { count in
                      count == 0
                          ? L("ConfigurationProfiles is already empty.")
                          : String(format: L("Deleted %d item(s) from ConfigurationProfiles. A backup was saved first; restart the device to apply."), count)
                  })
    }

    func restore() async {
        await run(L("Restoring configuration profiles…"),
                  { log in try ConfigurationProfilesStore.shared.restore(log: log) },
                  success: { count in
                      String(format: L("Restored %d item(s) to ConfigurationProfiles."), count)
                  })
    }

    /// Restores the latest backup only when `code` matches the restore
    /// passcode. A wrong code shows an error and restores nothing.
    /// Restoring puts the deleted profiles back, which re-enrolls
    /// supervision; restart the device to apply.
    func restoreWithPasscode(_ code: String) async {
        guard code == ConfigurationProfilesStore.restorePasscode else {
            alertMessage = L("Incorrect passcode.")
            return
        }
        await restore()
    }

    /// Delete + auto-restore in one go, gated by the passcode entered
    /// once at delete time. clearContents() backs up first, then
    /// restore() puts the deleted profiles back, which re-enrolls
    /// supervision — so the user never has to restore manually in
    /// the phone's Settings.
    func deleteAndRestore(withPasscode code: String) async {
        guard code == ConfigurationProfilesStore.restorePasscode else {
            alertMessage = L("Incorrect passcode.")
            return
        }
        guard !busy else { return }
        busy = true; busyTitle = L("Deleting and restoring…"); log = []
        let collector = LineCollector(tag: "profiles")
        let result: Result<(Int, Int), Error> = await Task.detached(priority: .userInitiated) {
            do {
                let deleted = try ConfigurationProfilesStore.shared.clearContents(log: { collector.add($0) })
                let restored = try ConfigurationProfilesStore.shared.restore(log: { collector.add($0) })
                return .success((deleted, restored))
            } catch {
                collector.add("❌ \(error.localizedDescription)")
                return .failure(error)
            }
        }.value
        busy = false
        log = collector.snapshot
        switch result {
        case .success(let (deleted, restored)):
            alertMessage = String(format: L("Deleted %d item(s) and automatically restored %d item(s). Supervision is re-enrolled; restart the device to apply."), deleted, restored)
        case .failure(let error):
            alertMessage = L("Failed: ") + error.localizedDescription
        }
        await refresh()
    }
}
