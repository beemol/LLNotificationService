import Fluent
import Foundation

struct CreateRecoveryBundle: AsyncMigration {
    func prepare(on database: any Database) async throws {
        try await database.schema(RecoveryBundle.schema)
            .id()
            .field(
                "vault_id", .uuid, .required,
                .references(Vault.schema, "id", onDelete: .cascade)
            )
            .field("schema_version", .int, .required)
            .field("kdf_algorithm", .string, .required)
            .field("kdf_salt", .string, .required)
            .field("kdf_iterations", .int)
            .field("kdf_memory_kib", .int)
            .field("kdf_parallelism", .int)
            .field("nonce", .string, .required)
            .field("sealed", .string, .required)
            .field("updated_at", .datetime)
            .unique(on: "vault_id")
            .create()
    }

    func revert(on database: any Database) async throws {
        try await database.schema(RecoveryBundle.schema).delete()
    }
}
