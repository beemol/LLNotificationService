import NIOSSL
import Fluent
import FluentSQLiteDriver
import Vapor

public func configure(_ app: Application) async throws {
    if app.environment == .testing {
        app.databases.use(.sqlite(.memory), as: .sqlite)
    } else {
        let databasePath = Environment.get("DATABASE_PATH") ?? "db.sqlite"
        app.databases.use(.sqlite(.file(databasePath)), as: .sqlite)
    }

    // Reject oversized bodies before decoding (cheap DoS guard).
    app.routes.defaultMaxBodySize = "16kb"

    // Converts VaultError into the contract JSON. Appended last = closest to routes,
    // so it runs inside Vapor's default ErrorMiddleware.
    app.middleware.use(VaultErrorMiddleware())

    app.migrations.add(CreateVault())
    app.migrations.add(CreateVaultRecord())
    app.migrations.add(CreateRecoveryBundle())

    let rateLimit = app.environment == .testing
        ? VaultRateLimitConfiguration.testing
        : VaultRateLimitConfiguration.production

    try routes(app, rateLimit: rateLimit)
}
