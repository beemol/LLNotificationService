@testable import LLNotificationService
import VaporTesting
import Testing
import Fluent
import LLDomain

@Suite("App Tests with DB", .serialized)
struct LLNotificationServiceTests {

    @Test("Recovery bundle round-trip")
    func recoveryBundleRoundTrip() async throws {
        try await withApp { app in
            let vaultID = UUID()
            let token = Base64URL.encode(Data(repeating: 0x01, count: 32))
            let create = CreateVaultRequest(id: vaultID, authKey: token)

            try await app.testing().test(.POST, "v1/vaults", beforeRequest: { req in
                try req.content.encode(create)
            }, afterResponse: { res async in
                #expect(res.status == .created, "body: \(res.body.string)")
            })

            let bundle = recoveryBundle(vaultID: vaultID)
            let body = UpsertVaultRecoveryBundleRequest(bundle: bundle)

            // No bearer token → 401.
            try await app.testing().test(.PUT, "v1/vaults/\(vaultID)/recovery", beforeRequest: { req in
                try req.content.encode(body)
            }, afterResponse: { res async in
                #expect(res.status == .unauthorized, "body: \(res.body.string)")
            })

            // Authenticated PUT → 204.
            try await app.testing().test(.PUT, "v1/vaults/\(vaultID)/recovery", beforeRequest: { req in
                req.headers.bearerAuthorization = .init(token: token)
                try req.content.encode(body)
            }, afterResponse: { res async in
                #expect(res.status == .noContent, "body: \(res.body.string)")
            })

            // Unauthenticated GET → 200 and the same bundle.
            try await app.testing().test(.GET, "v1/vaults/\(vaultID)/recovery", beforeRequest: { _ in
            }, afterResponse: { res async throws in
                #expect(res.status == .ok, "body: \(res.body.string)")
                #expect(try res.content.decode(VaultRecoveryBundle.self) == bundle)
            })

            // Replace the bundle: GET returns the new one.
            let replacement = recoveryBundle(vaultID: vaultID, fill: 0x44)
            try await app.testing().test(.PUT, "v1/vaults/\(vaultID)/recovery", beforeRequest: { req in
                req.headers.bearerAuthorization = .init(token: token)
                try req.content.encode(UpsertVaultRecoveryBundleRequest(bundle: replacement))
            }, afterResponse: { res async in
                #expect(res.status == .noContent, "body: \(res.body.string)")
            })

            try await app.testing().test(.GET, "v1/vaults/\(vaultID)/recovery", beforeRequest: { _ in
            }, afterResponse: { res async throws in
                #expect(try res.content.decode(VaultRecoveryBundle.self) == replacement)
            })

            // Bundle whose vaultId doesn't match the path → 400.
            let mismatched = UpsertVaultRecoveryBundleRequest(bundle: recoveryBundle(vaultID: UUID()))
            try await app.testing().test(.PUT, "v1/vaults/\(vaultID)/recovery", beforeRequest: { req in
                req.headers.bearerAuthorization = .init(token: token)
                try req.content.encode(mismatched)
            }, afterResponse: { res async throws in
                #expect(res.status == .badRequest, "body: \(res.body.string)")
                #expect(try res.content.decode(VaultErrorResponse.self).code == .invalidRequest)
            })

            // Unknown vault → 404.
            try await app.testing().test(.GET, "v1/vaults/\(UUID())/recovery", beforeRequest: { _ in
            }, afterResponse: { res async in
                #expect(res.status == .notFound, "body: \(res.body.string)")
            })
        }
    }

    private func recoveryBundle(vaultID: UUID, fill: UInt8 = 0x33) -> VaultRecoveryBundle {
        VaultRecoveryBundle(
            vaultId: vaultID,
            kdf: .pbkdf2SHA256(salt: Base64URL.encode(Data(repeating: 0x11, count: 16))),
            nonce: Base64URL.encode(Data(repeating: 0x22, count: VaultAPIContract.nonceByteCount)),
            sealed: Base64URL.encode(Data(repeating: fill, count: 32))
        )
    }

    private func withApp(_ test: (Application) async throws -> Void) async throws {
        let app = try await Application.make(.testing)
        do {
            try await configure(app)
            try await app.autoMigrate()
            try await test(app)
        } catch {
            try await app.asyncShutdown()
            throw error
        }
        try await app.asyncShutdown()
    }

    @Test("VaultAuth pure")
    func testVaultAuth() async throws {
        // SHA-256("abc") — published NIST test vector
        #expect(
            VaultAuth.hashToken("abc") ==
            "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        )
        #expect(VaultAuth.hashToken("abc") == VaultAuth.hashToken("abc"))
        #expect(VaultAuth.hashToken("abc") != VaultAuth.hashToken("abd"))
    }

    @Test("Creating a vault")
    func createVault() async throws {
        try await withApp { app in
            let vaultID = UUID()
            let token = Base64URL.encode(Data(repeating: 0xAB, count: 32))
            let request = CreateVaultRequest(id: vaultID, authKey: token)

            // B. Create vault
            try await app.testing().test(.POST, "v1/vaults", beforeRequest: { req in
                try req.content.encode(request)
            }, afterResponse: { res async throws in
                #expect(res.status == .created, "body: \(res.body.string)")
                let meta = try res.content.decode(VaultMetaResponse.self)
                #expect(meta.headVersion == 0)
                #expect(meta.schemaVersion == VaultAPIContract.schemaVersion)
            })

            // Second call with the same id + token must not create a second vault.
            try await app.testing().test(.POST, "v1/vaults", beforeRequest: { req in
                try req.content.encode(request)
            }, afterResponse: { res async in
                #expect(res.status == .ok, "body: \(res.body.string)")
            })

            // Direct DB check: exactly one row.
            #expect(try await Vault.query(on: app.db).count() == 1)

            // Third call with the same id + different -> 409.
            let token2 = Base64URL.encode(Data(repeating: 0xAC, count: 32))
            let request2 = CreateVaultRequest(id: vaultID, authKey: token2)
            try await app.testing().test(.POST, "v1/vaults", beforeRequest: { req in
                try req.content.encode(request2)
            }, afterResponse: { res async throws in
                #expect(res.status == .conflict, "body: \(res.body.string)")
                let error = try res.content.decode(VaultErrorResponse.self)
                #expect(error.code == .conflict)
            })

            #expect(try await Vault.query(on: app.db).count() == 1)

            let token3 = Base64URL.encode(Data(repeating: 0xAC, count: 31))
            let request3 = CreateVaultRequest(id: vaultID, authKey: token3)
            try await app.testing().test(.POST, "v1/vaults", beforeRequest: { req in
                try req.content.encode(request3)
            }, afterResponse: { res async throws in
                #expect(res.status == .badRequest, "body: \(res.body.string)")
                let error = try res.content.decode(VaultErrorResponse.self)
                #expect(error.code == .invalidRequest)
            })

            #expect(try await Vault.query(on: app.db).count() == 1)
            
            let request4 = CreateVaultRequest(id: vaultID, authKey: token, schemaVersion: 99)
            
            try await app.testing().test(.POST, "v1/vaults", beforeRequest: { req in
                try req.content.encode(request4)
            }, afterResponse: { res async throws in
                #expect(res.status == .unprocessableEntity, "body: \(res.body.string)")
                let error = try res.content.decode(VaultErrorResponse.self)
                #expect(error.code == .unsupportedSchema)
            })

            #expect(try await Vault.query(on: app.db).count() == 1)

            // Malformed JSON → 400 (not 500)
            try await app.testing().test(.POST, "v1/vaults", beforeRequest: { req in
                req.headers.bearerAuthorization = .init(token: token)
                let body = "{fhskd ==- fsdljf}" // bad json
                try req.content.encode(body)
            }, afterResponse: { res async throws in
                #expect(res.status == .badRequest, "body: \(res.body.string)")
            })

            #expect(try await Vault.query(on: app.db).count() == 1)

            // C. Auth
            // 9. GET /meta with no header → 401.
            try await app.testing().test(.GET, "v1/vaults/\(vaultID)/meta", beforeRequest: { req in
                // no header
                let body = ""
                try req.content.encode(body)
            }, afterResponse: { res async throws in
                #expect(res.status == .unauthorized, "body: \(res.body.string)")
            })
            
            // 10. Wrong token → 401.
            try await app.testing().test(.GET, "v1/vaults/\(vaultID)/meta", beforeRequest: { req in
                let badToken = Base64URL.encode(Data(repeating: 0xAA, count: 32))
                req.headers.bearerAuthorization = .init(token: badToken)
                let body = ""
                try req.content.encode(body)
            }, afterResponse: { res async throws in
                #expect(res.status == .unauthorized, "body: \(res.body.string)")
            })
            
            // 11. Random UUID → 404.
            try await app.testing().test(.GET, "v1/vaults/\(UUID())/meta", beforeRequest: { req in
                req.headers.bearerAuthorization = .init(token: token)
                let body = ""
                try req.content.encode(body)
            }, afterResponse: { res async throws in
                #expect(res.status == .notFound, "body: \(res.body.string)")
            })
        }
        
        // TODO: add rest of the coverage for Vault
        
//        D. Upsert
//        12. First write → 200, revision == 1, DB row matches, vault headVersion == 1.
//        13. Same recordVersion again → 409, body decodes to VaultErrorResponse with currentRecordVersion == 1.
//        14. Higher recordVersion → 200, revision == 2.
//        15. Path recordID ≠ body recordId → 400.
//        16. Nonce of 8 bytes → 400; sealed of 8 bytes → 400; recordId with / → 400.
        
//        E. Pull
//        17. since=0 returns the record, cursor equals its revision, headVersion correct.
//        18. Pull with since=cursor → empty records, same cursor.
//        19. Two records with limit=1 → returns one, and the second pull returns the other (cursor pagination).
//        20. Tombstone (deleted: true, version+1) appears in pull with deleted == true.
//        21. since=-1 → 400.
//        F. Meta and delete
//        22. meta reflects headVersion after writes.
//        23. DELETE /v1/vaults/:id → 204; vault gone; VaultRecord.query(...).count() == 0 proves cascade (this also verifies SQLite FK enforcement).
//        24. Delete with wrong token → 401 and vault still exists.
//        G. Limits (optional)
//        25. Body larger than 16 KB → 413.
//        26. Concurrency (advanced): two parallel upserts with the same version → exactly one 200, one 409. Use withThrowingTaskGroup; treat it as a design check, not a strict guarantee, while on SQLite.
    }
}
