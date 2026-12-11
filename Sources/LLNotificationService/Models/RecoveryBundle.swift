import Fluent
import Foundation
import LLDomain

/// One password-wrapped recovery bundle per vault. The server stores it as-is
/// and cannot open it.
final class RecoveryBundle: Model, @unchecked Sendable {
    static let schema = "vault_recovery_bundles"

    @ID(key: .id)
    var id: UUID?

    @Parent(key: "vault_id")
    var vault: Vault

    @Field(key: "schema_version")
    var schemaVersion: Int

    @Field(key: "kdf_algorithm")
    var kdfAlgorithm: String

    @Field(key: "kdf_salt")
    var kdfSalt: String

    @OptionalField(key: "kdf_iterations")
    var kdfIterations: Int?

    @OptionalField(key: "kdf_memory_kib")
    var kdfMemoryKiB: Int?

    @OptionalField(key: "kdf_parallelism")
    var kdfParallelism: Int?

    @Field(key: "nonce")
    var nonce: String

    @Field(key: "sealed")
    var sealed: String

    @Timestamp(key: "updated_at", on: .update)
    var updatedAt: Date?

    init() {}

    init(vaultID: UUID, bundle: VaultRecoveryBundle) {
        self.$vault.id = vaultID
        self.schemaVersion = bundle.schemaVersion
        self.kdfAlgorithm = bundle.kdf.algorithm.rawValue
        self.kdfSalt = bundle.kdf.salt
        self.kdfIterations = bundle.kdf.iterations
        self.kdfMemoryKiB = bundle.kdf.memoryKiB
        self.kdfParallelism = bundle.kdf.parallelism
        self.nonce = bundle.nonce
        self.sealed = bundle.sealed
    }

    func apply(_ bundle: VaultRecoveryBundle) {
        schemaVersion = bundle.schemaVersion
        kdfAlgorithm = bundle.kdf.algorithm.rawValue
        kdfSalt = bundle.kdf.salt
        kdfIterations = bundle.kdf.iterations
        kdfMemoryKiB = bundle.kdf.memoryKiB
        kdfParallelism = bundle.kdf.parallelism
        nonce = bundle.nonce
        sealed = bundle.sealed
    }

    func makeBundle(vaultID: UUID) -> VaultRecoveryBundle? {
        guard let algorithm = VaultKDFAlgorithm(rawValue: kdfAlgorithm) else {
            return nil
        }

        return VaultRecoveryBundle(
            vaultId: vaultID,
            kdf: VaultKDFParameters(
                algorithm: algorithm,
                salt: kdfSalt,
                iterations: kdfIterations,
                memoryKiB: kdfMemoryKiB,
                parallelism: kdfParallelism
            ),
            nonce: nonce,
            sealed: sealed,
            schemaVersion: schemaVersion
        )
    }
}
