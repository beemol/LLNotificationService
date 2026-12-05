import Fluent
import Foundation

final class VaultRecord: Model, @unchecked Sendable {
    static let schema = "vault_records"

    @ID(key: .id)
    var id: UUID?

    @Parent(key: "vault_id")
    var vault: Vault

    @Field(key: "record_id")
    var recordID: String

    @Field(key: "key_version")
    var keyVersion: Int

    @Field(key: "record_version")
    var recordVersion: Int64

    @Field(key: "revision")
    var revision: Int64

    @Field(key: "nonce")
    var nonce: String

    @Field(key: "sealed")
    var sealed: String

    @Field(key: "deleted")
    var isDeleted: Bool

    @Timestamp(key: "updated_at", on: .update)
    var updatedAt: Date?

    init() {}

    init(
        vaultID: UUID,
        recordID: String,
        keyVersion: Int,
        recordVersion: Int64,
        revision: Int64,
        nonce: String,
        sealed: String,
        isDeleted: Bool
    ) {
        self.$vault.id = vaultID
        self.recordID = recordID
        self.keyVersion = keyVersion
        self.recordVersion = recordVersion
        self.revision = revision
        self.nonce = nonce
        self.sealed = sealed
        self.isDeleted = isDeleted
    }
}
