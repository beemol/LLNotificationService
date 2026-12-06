import Crypto
import Foundation
import Fluent 
import Vapor

enum VaultAuth {
    /// Hex SHA-256. One-way: the DB never contains the bearer token itself.
    static func hashToken(_ token: String) -> String {
        SHA256.hash(data: Data(token.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
    }

    static func extractToken(from request: Request) throws -> String {
        guard let bearer = request.headers.bearerAuthorization, !bearer.token.isEmpty else {
            throw VaultError.unauthorized()
        }
        return bearer.token
    }

    /// Fetches the vault and verifies the token. 404 for unknown vault,
    /// 401 for an existing vault with a wrong token.
    static func authorize(vaultID: UUID, on database: any Database, token: String) async throws -> Vault {
        guard let vault = try await Vault.find(vaultID, on: database) else {
            throw VaultError.notFound()
        }
        guard constantTimeEquals(vault.authKeyHash, hashToken(token)) else {
            throw VaultError.unauthorized()
        }
        return vault
    }

    static func constantTimeEquals(_ lhs: String, _ rhs: String) -> Bool {
        let left = Array(lhs.utf8)
        let right = Array(rhs.utf8)
        guard left.count == right.count else { return false }

        var difference: UInt8 = 0
        for index in left.indices {
            difference |= left[index] ^ right[index]
        }
        return difference == 0
    }
}
