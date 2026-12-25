import Foundation
import GRDB

/// A local project workspace. Repository credentials are deliberately not part of this model:
/// GitHub tokens must live in Keychain and only a credential reference may be stored here.
struct WorkspaceProject: Identifiable, Hashable, Sendable {
    let id: UUID
    var name: String
    var repositoryURL: String?
    var defaultBranch: String
    let createdAt: Date
    var updatedAt: Date
}

/// Local CRUD for project workspaces. The store is bound to one session-partition database;
/// it never switches the active partition behind the caller's back.
final class WorkspaceProjectStore: @unchecked Sendable {
    private let dbPool: DatabasePool

    init(dbPool: DatabasePool) {
        self.dbPool = dbPool
    }

    static func forPartition(_ uid: String) -> WorkspaceProjectStore? {
        (try? DatabaseManager.shared.openIfNeeded(for: uid)).map(WorkspaceProjectStore.init(dbPool:))
    }

    func fetchAll() throws -> [WorkspaceProject] {
        try dbPool.read { db in
            try Row.fetchAll(
                db,
                sql: """
                    SELECT id, name, repositoryURL, defaultBranch, createdAt, updatedAt
                    FROM workspace_project
                    ORDER BY updatedAt DESC, id ASC
                    """
            ).compactMap(Self.decode)
        }
    }

    func fetch(id: UUID) throws -> WorkspaceProject? {
        try dbPool.read { db in
            try Row.fetchOne(
                db,
                sql: """
                    SELECT id, name, repositoryURL, defaultBranch, createdAt, updatedAt
                    FROM workspace_project
                    WHERE id = ?
                    """,
                arguments: [id.uuidString.lowercased()]
            ).flatMap(Self.decode)
        }
    }

    @discardableResult
    func create(name: String, repositoryURL: String? = nil, defaultBranch: String = "main") throws -> WorkspaceProject {
        let normalizedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedName.isEmpty else { throw WorkspaceProjectError.emptyName }
        let normalizedURL = Self.normalizedRepositoryURL(repositoryURL)
        let now = Date()
        let project = WorkspaceProject(
            id: UUID(),
            name: normalizedName,
            repositoryURL: normalizedURL,
            defaultBranch: Self.normalizedBranch(defaultBranch),
            createdAt: now,
            updatedAt: now
        )
        try dbPool.write { db in
            try db.execute(
                sql: """
                    INSERT INTO workspace_project
                    (id, name, repositoryURL, defaultBranch, createdAt, updatedAt)
                    VALUES (?, ?, ?, ?, ?, ?)
                    """,
                arguments: [
                    project.id.uuidString.lowercased(),
                    project.name,
                    project.repositoryURL,
                    project.defaultBranch,
                    project.createdAt.timeIntervalSince1970,
                    project.updatedAt.timeIntervalSince1970
                ]
            )
        }
        return project
    }

    func update(
        id: UUID,
        name: String,
        repositoryURL: String?,
        defaultBranch: String
    ) throws {
        let normalizedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedName.isEmpty else { throw WorkspaceProjectError.emptyName }
        try dbPool.write { db in
            try db.execute(
                sql: """
                    UPDATE workspace_project
                    SET name = ?, repositoryURL = ?, defaultBranch = ?, updatedAt = ?
                    WHERE id = ?
                    """,
                arguments: [
                    normalizedName,
                    Self.normalizedRepositoryURL(repositoryURL),
                    Self.normalizedBranch(defaultBranch),
                    Date().timeIntervalSince1970,
                    id.uuidString.lowercased()
                ]
            )
            guard db.changesCount == 1 else { throw WorkspaceProjectError.notFound }
        }
    }

    /// Deleting a project intentionally cascades to project conversations and project-scoped memory
    /// through the database foreign keys. Callers must obtain explicit user confirmation first.
    func delete(id: UUID) throws {
        try dbPool.write { db in
            try db.execute(
                sql: "DELETE FROM workspace_project WHERE id = ?",
                arguments: [id.uuidString.lowercased()]
            )
            guard db.changesCount == 1 else { throw WorkspaceProjectError.notFound }
        }
    }

    private static func decode(_ row: Row) -> WorkspaceProject? {
        guard let rawID: String = row["id"], let id = UUID(uuidString: rawID),
              let name: String = row["name"],
              let defaultBranch: String = row["defaultBranch"],
              let createdAt: Double = row["createdAt"],
              let updatedAt: Double = row["updatedAt"] else {
            return nil
        }
        return WorkspaceProject(
            id: id,
            name: name,
            repositoryURL: row["repositoryURL"],
            defaultBranch: defaultBranch,
            createdAt: Date(timeIntervalSince1970: createdAt),
            updatedAt: Date(timeIntervalSince1970: updatedAt)
        )
    }

    private static func normalizedRepositoryURL(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func normalizedBranch(_ value: String) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "main" : trimmed
    }
}

enum WorkspaceProjectError: Error, Equatable {
    case emptyName
    case notFound
}
