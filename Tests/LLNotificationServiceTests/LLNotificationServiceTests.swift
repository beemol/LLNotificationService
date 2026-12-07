@testable import LLNotificationService
import VaporTesting
import Testing
import Fluent
import LLDomain

@Suite("App Tests with DB", .serialized)
struct LLNotificationServiceTests {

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
        let token = "uagdfshsdl jfahlsdhf lashdf lahsdlf asiduf lsdf"
        let hashedToken = SHA256.hash(data: Data(token.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
        #expect(hashedToken == VaultAuth.hashToken(token))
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
        
//        D. Upsert
//        12. First write → 200, revision == 1, DB row matches, vault headVersion == 1.
//        13. Same recordVersion again → 409, body decodes to VaultErrorResponse with currentRecordVersion == 1.
//        14. Higher recordVersion → 200, revision == 2.
//        15. Path recordID ≠ body recordId → 400.
//        16. Nonce of 8 bytes → 400; sealed of 8 bytes → 400; recordId with / → 400.
        
        
    }

   // @Test("Make a simpe POST request")
   // func simplePost() async throws {
   //     try await withApp { app in
   //          try await app.testing().test(
   //              .POST,
   //              "v1/vaults",
   //              beforeRequest: { req in
   //                  try req.content.encode(request)   // sets Content-Type: application/json
   //              },
   //              afterResponse: { res async throws in
   //                  #expect(res.status == .created)
   //                  let meta = try res.content.decode(VaultMetaResponse.self)
   //                  #expect(meta.headVersion == 0)
   //              }
   //          )
   //     }
   // }
   
   // @Test("Test Hello World Route")
   // func helloWorld() async throws {
   //     try await withApp { app in
   //         try await app.testing().test(.GET, "hello", afterResponse: { res async in
   //             #expect(res.status == .ok)
   //             #expect(res.body.string == "Hello, world!")
   //         })
   //     }
   // }
   // 
   // @Test("Getting all the Todos")
   // func getAllTodos() async throws {
   //     try await withApp { app in
   //         let sampleTodos = [Todo(title: "sample1"), Todo(title: "sample2")]
   //         try await sampleTodos.create(on: app.db)
   //         
   //         try await app.testing().test(.GET, "todos", afterResponse: { res async throws in
   //             #expect(res.status == .ok)
   //             #expect(try
   //                 res.content.decode([TodoDTO].self).sorted(by: { ($0.title ?? "") < ($1.title ?? "") }) ==
   //                 sampleTodos.map { $0.toDTO() }.sorted(by: { ($0.title ?? "") < ($1.title ?? "") })
   //             )
   //         })
   //     }
   // }
   // 
   // @Test("Creating a Todo")
   // func createTodo() async throws {
   //     let newDTO = TodoDTO(id: nil, title: "test")
   //     
   //     try await withApp { app in
   //         try await app.testing().test(.POST, "todos", beforeRequest: { req in
   //             try req.content.encode(newDTO)
   //         }, afterResponse: { res async throws in
   //             #expect(res.status == .ok)
   //             let models = try await Todo.query(on: app.db).all()
   //             #expect(models.map({ $0.toDTO().title }) == [newDTO.title])
   //         })
   //     }
   // }
   // 
   // @Test("Deleting a Todo")
   // func deleteTodo() async throws {
   //     let testTodos = [Todo(title: "test1"), Todo(title: "test2")]
   //     
   //     try await withApp { app in
   //         try await testTodos.create(on: app.db)
   //         
   //         try await app.testing().test(.DELETE, "todos/\(testTodos[0].requireID())", afterResponse: { res async throws in
   //             #expect(res.status == .noContent)
   //             let model = try await Todo.find(testTodos[0].id, on: app.db)
   //             #expect(model == nil)
   //         })
   //     }
   // }
}
