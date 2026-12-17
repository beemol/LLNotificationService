import Fluent
import Vapor

func routes(_ app: Application, rateLimit: VaultRateLimitConfiguration) throws {

    app.get("health") { req async -> [String: String] in
        ["status": "ok"]
    }

    try app.register(collection: VaultController(rateLimit: rateLimit))
}
