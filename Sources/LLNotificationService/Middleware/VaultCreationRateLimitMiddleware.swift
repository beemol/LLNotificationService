//
//  VaultCreationRateLimitMiddleware.swift
//  LLNotificationService
//
//  Created by Aleh Fiodarau on 12/17/26.
//

import Vapor

struct VaultCreationRateLimitMiddleware: AsyncMiddleware {
    private let limiter: SlidingWindowRateLimiter

    init(limiter: SlidingWindowRateLimiter) {
        self.limiter = limiter
    }

    func respond(
        to request: Request,
        chainingTo next: any AsyncResponder
    ) async throws -> Response {
        let clientID = request.remoteAddress?.ipAddress ?? "unknown"

        guard let retryAfter = await limiter.checkRequest(for: clientID) else {
            return try await next.respond(to: request)
        }

        let response = Response(status: .tooManyRequests)

        response.headers.replaceOrAdd(
            name: .retryAfter,
            value: String(Int(ceil(retryAfter)))
        )

        return response
    }
}
