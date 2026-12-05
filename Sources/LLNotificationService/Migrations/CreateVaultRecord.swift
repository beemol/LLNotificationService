import Fluent
import Foundation

struct CreateVaultRecord: AsyncMigration {
    func prepare(on database: any Database) async throws {
        try await database.schema(VaultRecord.schema)
            .id()
            .field(
                "vault_id", .uuid, .required,
                .references(Vault.schema, "id", onDelete: .cascade)
            )
            .field("record_id", .string, .required)
            .field("key_version", .int, .required)
            .field("record_version", .int64, .required)
            .field("revision", .int64, .required)
            .field("nonce", .string, .required)
            .field("sealed", .string, .required)
            .field("deleted", .bool, .required)
            .field("updated_at", .datetime)
            .unique(on: "vault_id", "record_id")
            .create()
    }

    func revert(on database: any Database) async throws {
        try await database.schema(VaultRecord.schema).delete()
    }
}
