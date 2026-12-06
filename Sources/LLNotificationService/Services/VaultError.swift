import Vapor
import LLDomain

/// Errors thrown by the vault API, carrying the wire-format code.
struct VaultError: Error, Sendable {
    let status: HTTPStatus
    let code: VaultAPIErrorCode
    let message: String?
    let currentRecordVersion: Int64?

    static func unauthorized(_ message: String = "Missing or invalid vault token") -> VaultError {
        VaultError(status: .unauthorized, code: .unauthorized, message: message, currentRecordVersion: nil)
    }

    static func notFound() -> VaultError {
        VaultError(status: .notFound, code: .notFound, message: "Vault not found", currentRecordVersion: nil)
    }

    static func invalid(_ message: String) -> VaultError {
        VaultError(status: .badRequest, code: .invalidRequest, message: message, currentRecordVersion: nil)
    }

    static func conflict(current: Int64) -> VaultError {
        VaultError(status: .conflict, code: .conflict, message: "Record version is stale", currentRecordVersion: current)
    }

    static func unsupportedSchema(_ version: Int) -> VaultError {
        VaultError(
            status: .unprocessableEntity,
            code: .unsupportedSchema,
            message: "Unsupported schema version \(version)",
            currentRecordVersion: nil
        )
    }
}

/// Turns `VaultError` into the client-facing JSON body. Other errors pass through
/// to Vapor's default error handling.
struct VaultErrorMiddleware: AsyncMiddleware {
    func respond(to request: Request, chainingTo next: any AsyncResponder) async throws -> Response {
        do {
            return try await next.respond(to: request)
        } catch let error as VaultError {
            let body = VaultErrorResponse(
                code: error.code,
                message: error.message,
                currentRecordVersion: error.currentRecordVersion
            )
            let data = try JSONEncoder().encode(body)
            let response = Response(status: error.status)
            response.headers.contentType = .json
            response.body = .init(data: data)
            return response
        }
    }
}
