import Fluent
import Vapor
import LLDomain

struct VaultController: RouteCollection {
    private let rateLimit: VaultRateLimitConfiguration

    init(rateLimit: VaultRateLimitConfiguration) {
        self.rateLimit = rateLimit
    }
    
    func boot(routes: any RoutesBuilder) throws {
        let path = PathComponent(stringLiteral: VaultAPIContract.pathPrefix)
        let vaults = routes.grouped(path, "vaults")
        
        let rateLimitedVaults = vaults.grouped(
            VaultCreationRateLimitMiddleware(
                limiter: SlidingWindowRateLimiter(
                    limit: rateLimit.limit,
                    window: rateLimit.window
                )
            )
        )

        rateLimitedVaults.post(use: create)

        vaults.group(":vaultID") { vault in
            vault.get("meta", use: meta)
            vault.delete(use: deleteVault)
            vault.get("records", use: pull)
            vault.put("records", ":recordID", use: upsert)
            vault.get("recovery", use: getRecovery)
            vault.put("recovery", use: putRecovery)
        }
    }

    // MARK: - POST /v1/vaults

    @Sendable
    func create(req: Request) async throws -> Response {
        let body: CreateVaultRequest
        do {
            body = try req.content.decode(CreateVaultRequest.self)
        } catch {
            throw VaultError.invalid("Malformed request body")
        }

        do {
            try body.validate()
        } catch VaultWireValidationError.invalidAuthKey {
            throw VaultError.invalid("authKey must be base64url of 32 bytes")
        } catch VaultWireValidationError.unsupportedSchemaVersion(let version) {
            throw VaultError.unsupportedSchema(version)
        } catch {
            throw VaultError.invalid("Invalid vault request")
        }

        let tokenHash = VaultAuth.hashToken(body.authKey)

        // Idempotent: same id + same token returns the existing vault.
        let result: (VaultMetaResponse, HTTPStatus) = try await req.db.transaction { db in
            if let existing = try await Vault.find(body.id, on: db) {
                guard VaultAuth.constantTimeEquals(existing.authKeyHash, tokenHash) else {
                    throw VaultError.conflict(current: existing.headVersion)
                }
                return (VaultMetaResponse(headVersion: existing.headVersion, schemaVersion: existing.schemaVersion), .ok)
            }

            let vault = Vault(id: body.id, authKeyHash: tokenHash, schemaVersion: body.schemaVersion)
            try await vault.save(on: db)
            return (VaultMetaResponse(headVersion: vault.headVersion, schemaVersion: vault.schemaVersion), .created)
        }

        return try Self.jsonResponse(result.0, status: result.1)
    }

    // MARK: - PUT /v1/vaults/:vaultID/records/:recordID

    // TODO: this is safe for one user; when you move to Postgres,
    // replace it with an atomic UPDATE vaults SET head_version = head_version + 1 RETURNING head_version.
    @Sendable
    func upsert(req: Request) async throws -> UpsertVaultRecordResponse {
        let vaultID = try req.parameters.require("vaultID", as: UUID.self)
        let recordID = try req.parameters.require("recordID", as: String.self)

        let body: UpsertVaultRecordRequest
        do {
            body = try req.content.decode(UpsertVaultRecordRequest.self)
        } catch {
            throw VaultError.invalid("Malformed request body")
        }

        let envelope = body.envelope
        do {
            try envelope.validate()
        } catch {
            throw VaultError.invalid("Invalid envelope")
        }

        guard envelope.recordId == recordID else {
            throw VaultError.invalid("recordID in path does not match the envelope")
        }

        let token = try VaultAuth.extractToken(from: req)

        return try await req.db.transaction { db in
            _ = try await VaultAuth.authorize(vaultID: vaultID, on: db, token: token)

            let existing = try await VaultRecord.query(on: db)
                .filter(\.$vault.$id == vaultID)
                .filter(\.$recordID == recordID)
                .first()

            // Optimistic concurrency: accept only strictly newer versions.
            if let existing, existing.recordVersion >= envelope.recordVersion {
                throw VaultError.conflict(current: existing.recordVersion)
            }

            // Re-fetch inside the transaction so head_version is current.
            guard let vault = try await Vault.find(vaultID, on: db) else {
                throw VaultError.notFound()
            }
            vault.headVersion += 1
            try await vault.save(on: db)

            let record = existing ?? VaultRecord(
                vaultID: vaultID,
                recordID: recordID,
                keyVersion: envelope.keyVersion,
                recordVersion: envelope.recordVersion,
                revision: vault.headVersion,
                nonce: envelope.nonce,
                sealed: envelope.sealed,
                isDeleted: envelope.deleted
            )

            record.keyVersion = envelope.keyVersion
            record.recordVersion = envelope.recordVersion
            record.revision = vault.headVersion
            record.nonce = envelope.nonce
            record.sealed = envelope.sealed
            record.isDeleted = envelope.deleted
            try await record.save(on: db)

            return UpsertVaultRecordResponse(
                recordVersion: record.recordVersion,
                revision: record.revision
            )
        }
    }

    // MARK: - GET /v1/vaults/:vaultID/records?since=&limit=

    @Sendable
    func pull(req: Request) async throws -> VaultPullResponse {
        let vaultID = try req.parameters.require("vaultID", as: UUID.self)
        let token = try VaultAuth.extractToken(from: req)

        let vault = try await VaultAuth.authorize(vaultID: vaultID, on: req.db, token: token)

        let since = req.query[Int64.self, at: "since"] ?? 0
        guard since >= 0 else {
            throw VaultError.invalid("since must be >= 0")
        }
        let requestedLimit = req.query[Int.self, at: "limit"] ?? 500
        let limit = max(1, min(requestedLimit, 500))

        let records = try await VaultRecord.query(on: req.db)
            .filter(\.$vault.$id == vaultID)
            .filter(\.$revision > since)
            .sort(\.$revision, .ascending)
            .limit(limit)
            .all()

        return VaultPullResponse(
            records: records.map(\.envelope),
            cursor: records.last?.revision ?? since,
            headVersion: vault.headVersion
        )
    }

    // MARK: - GET /v1/vaults/:vaultID/meta

    @Sendable
    func meta(req: Request) async throws -> VaultMetaResponse {
        let vaultID = try req.parameters.require("vaultID", as: UUID.self)
        let token = try VaultAuth.extractToken(from: req)

        let vault = try await VaultAuth.authorize(vaultID: vaultID, on: req.db, token: token)
        return VaultMetaResponse(
            headVersion: vault.headVersion,
            schemaVersion: vault.schemaVersion
        )
    }

    // MARK: - DELETE /v1/vaults/:vaultID

    @Sendable
    func deleteVault(req: Request) async throws -> HTTPStatus {
        let vaultID = try req.parameters.require("vaultID", as: UUID.self)
        let token = try VaultAuth.extractToken(from: req)

        let vault = try await VaultAuth.authorize(vaultID: vaultID, on: req.db, token: token)
        try await vault.delete(on: req.db) // records cascade at the DB level
        return .noContent
    }

    // MARK: - PUT /v1/vaults/:vaultID/recovery

    @Sendable
    func putRecovery(req: Request) async throws -> HTTPStatus {
        let vaultID = try req.parameters.require("vaultID", as: UUID.self)

        let body: UpsertVaultRecoveryBundleRequest
        do {
            body = try req.content.decode(UpsertVaultRecoveryBundleRequest.self)
        } catch {
            throw VaultError.invalid("Malformed request body")
        }

        do {
            try body.validate()
        } catch {
            throw VaultError.invalid("Invalid recovery bundle")
        }

        guard body.bundle.vaultId == vaultID else {
            throw VaultError.invalid("vaultID in path does not match the recovery bundle")
        }

        let token = try VaultAuth.extractToken(from: req)

        try await req.db.transaction { db in
            _ = try await VaultAuth.authorize(vaultID: vaultID, on: db, token: token)

            if let existing = try await RecoveryBundle.query(on: db)
                .filter(\.$vault.$id == vaultID)
                .first() {
                existing.apply(body.bundle)
                try await existing.save(on: db)
            } else {
                try await RecoveryBundle(vaultID: vaultID, bundle: body.bundle)
                    .save(on: db)
            }
        }

        return .noContent
    }

    // MARK: - GET /v1/vaults/:vaultID/recovery

    // Unauthenticated by design: a new device calls this before it has an auth key.
    @Sendable
    func getRecovery(req: Request) async throws -> VaultRecoveryBundle {
        let vaultID = try req.parameters.require("vaultID", as: UUID.self)

        guard let bundle = try await RecoveryBundle.query(on: req.db)
            .filter(\.$vault.$id == vaultID)
            .first(),
              let response = bundle.makeBundle(vaultID: vaultID) else {
            throw VaultError.notFound()
        }

        return response
    }

    // MARK: - Helpers

    private static func jsonResponse<T: Encodable>(_ value: T, status: HTTPStatus) throws -> Response {
        let data = try JSONEncoder().encode(value)
        let response = Response(status: status)
        response.headers.contentType = .json
        response.body = .init(data: data)
        return response
    }
}

private extension VaultRecord {
    var envelope: VaultRecordEnvelope {
        VaultRecordEnvelope(
            recordId: recordID,
            keyVersion: keyVersion,
            recordVersion: recordVersion,
            nonce: nonce,
            sealed: sealed,
            deleted: isDeleted
        )
    }
}
