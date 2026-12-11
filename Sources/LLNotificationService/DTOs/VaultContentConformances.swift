import Vapor
import LLDomain

// DTOs live in LLDomain. Declaring the conformance in the server module
// @retroactive is required because the type is declared in another module.
//  Content only needs Codable + Sendable, which the DTOs already are.
extension CreateVaultRequest: @retroactive Content {}
extension UpsertVaultRecordRequest: @retroactive Content {}
extension UpsertVaultRecordResponse: @retroactive Content {}
extension VaultPullResponse: @retroactive Content {}
extension VaultMetaResponse: @retroactive Content {}
extension VaultRecoveryBundle: @retroactive Content {}
extension UpsertVaultRecoveryBundleRequest: @retroactive Content {}
