/*
Sources/LLNotificationService/
  Models/Vault.swift                 // Fluent model
  Models/VaultRecord.swift
  Migrations/CreateVault.swift
  Migrations/CreateVaultRecord.swift
  DTOs/VaultDTOs.swift               // wire types (ideally shared with client)
  Controllers/VaultController.swift  // RouteCollection
  Services/VaultAuth.swift           // token hash + constant-time compare
 */

import Fluent
import Foundation
import LLDomain

final class Vault: Model, @unchecked Sendable {
    static let schema = "vaults"

    @ID(custom: .id, generatedBy: .user)
    var id: UUID?

    @Field(key: "auth_key_hash")
    var authKeyHash: String

    @Field(key: "schema_version")
    var schemaVersion: Int

    @Field(key: "head_version")
    var headVersion: Int64

    @Timestamp(key: "created_at", on: .create)
    var createdAt: Date?

    init() {}

    init(
        id: UUID,
        authKeyHash: String,
        schemaVersion: Int = VaultAPIContract.schemaVersion,
        headVersion: Int64 = 0
    ) {
        self.id = id
        self.authKeyHash = authKeyHash
        self.schemaVersion = schemaVersion
        self.headVersion = headVersion
    }
}
