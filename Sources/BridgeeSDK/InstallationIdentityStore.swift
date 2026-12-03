import Foundation
import CryptoKit
import SQLite3
import Darwin

/// Registro privado; commit antes da rede. Não contém credenciais.
internal final class InstallationIdentityStore {
    private static let processLock = NSLock()
    private let directory: URL?
    private let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
    internal enum Failure: Error { case unavailable }
    init(directory: URL? = nil) {
        self.directory = directory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("ai.bridgee.installation", isDirectory: true)
    }
    func getOrCreate(tenant: String) throws -> String { try access(tenant: tenant, claim: false).id }
    func claimDelivery(tenant: String) throws -> Bool { try access(tenant: tenant, claim: true).claimed }
    private func access(tenant: String, claim: Bool) throws -> (id: String, claimed: Bool) {
        Self.processLock.lock(); defer { Self.processLock.unlock() }
        do {
            guard let directory = directory, !tenant.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw Failure.unavailable }
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            var excluded = URLResourceValues(); excluded.isExcludedFromBackup = true
            var location = directory; try location.setResourceValues(excluded)
            let descriptor = Darwin.open(directory.appendingPathComponent("identity.lock").path, O_CREAT | O_RDWR, S_IRUSR | S_IWUSR)
            guard descriptor >= 0 else { throw Failure.unavailable }
            defer { Darwin.close(descriptor) }
            guard flock(descriptor, LOCK_EX | LOCK_NB) == 0 else { throw Failure.unavailable }
            defer { flock(descriptor, LOCK_UN) }
            let file = directory.appendingPathComponent("identity.sqlite")
            if FileManager.default.fileExists(atPath: file.path) {
                guard let count = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize, count > 0 else { throw Failure.unavailable }
            }
            var database: OpaquePointer?
            let opened = sqlite3_open_v2(file.path, &database, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX, nil)
            guard opened == SQLITE_OK, let db = database else { if let db = database { sqlite3_close(db) }; throw Failure.unavailable }
            defer { sqlite3_close(db) }
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
            #if os(iOS)
            try FileManager.default.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication], ofItemAtPath: file.path)
            #endif
            guard sqlite3_busy_timeout(db, 5000) == SQLITE_OK else { throw Failure.unavailable }
            try execute(db, "PRAGMA synchronous=FULL")
            try execute(db, "CREATE TABLE IF NOT EXISTS installations(scope TEXT PRIMARY KEY,installation_id TEXT NOT NULL UNIQUE,delivery_claimed INTEGER NOT NULL DEFAULT 0 CHECK(delivery_claimed IN (0,1)))")
            try execute(db, "BEGIN EXCLUSIVE")
            var committed = false; defer { if !committed { try? execute(db, "ROLLBACK") } }
            let scope = SHA256.hash(data: Data(tenant.utf8)).map { String(format: "%02x", $0) }.joined()
            try statement(db, "INSERT OR IGNORE INTO installations(scope,installation_id) VALUES(?,?)") { item in
                guard sqlite3_bind_text(item, 1, scope, -1, transient) == SQLITE_OK,
                      sqlite3_bind_text(item, 2, UUID().uuidString.lowercased(), -1, transient) == SQLITE_OK,
                      sqlite3_step(item) == SQLITE_DONE else { throw Failure.unavailable }
            }
            let result: (id: String, claimed: Bool) = try statement(db, "SELECT installation_id,delivery_claimed FROM installations WHERE scope=?") { item in
                guard sqlite3_bind_text(item, 1, scope, -1, transient) == SQLITE_OK,
                      sqlite3_step(item) == SQLITE_ROW, let raw = sqlite3_column_text(item, 0) else { throw Failure.unavailable }
                let id = String(cString: raw)
                guard id.range(of: "^[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$", options: .regularExpression) != nil else { throw Failure.unavailable }
                return (id, claim && sqlite3_column_int(item, 1) == 0)
            }
            if result.claimed {
                try statement(db, "UPDATE installations SET delivery_claimed=1 WHERE scope=?") { item in
                    guard sqlite3_bind_text(item, 1, scope, -1, transient) == SQLITE_OK,
                          sqlite3_step(item) == SQLITE_DONE else { throw Failure.unavailable }
                }
            }
            try execute(db, "COMMIT"); committed = true
            return result
        } catch { throw Failure.unavailable }
    }
    private func execute(_ db: OpaquePointer, _ sql: String) throws {
        guard sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else { throw Failure.unavailable }
    }
    private func statement<T>(_ db: OpaquePointer, _ sql: String, _ operation: (OpaquePointer) throws -> T) throws -> T {
        var value: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &value, nil) == SQLITE_OK, let item = value else { throw Failure.unavailable }
        defer { sqlite3_finalize(item) }
        return try operation(item)
    }
}
