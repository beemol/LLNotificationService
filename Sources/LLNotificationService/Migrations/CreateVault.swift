import Fluent
import Foundation

struct CreateVault: AsyncMigration {
    func prepare(on database: any Database) async throws {
        try await database.schema(Vault.schema)
            .id()
            .field("auth_key_hash", .string, .required)
            .field("schema_version", .int, .required)
            .field("head_version", .int64, .required)
            .field("created_at", .datetime)
            .create()
    }

    func revert(on database: any Database) async throws {
        try await database.schema(Vault.schema).delete()
    }
}
